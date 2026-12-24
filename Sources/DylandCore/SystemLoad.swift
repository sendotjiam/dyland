import Darwin
import Foundation
import IOKit

/// Cumulative CPU time counters for the whole machine, in scheduler ticks.
public struct CPUTicks: Equatable, Sendable {
    public var user: UInt32
    public var system: UInt32
    public var idle: UInt32
    public var nice: UInt32

    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public enum CPUSampler {
    private static let host = mach_host_self()

    /// Share of CPU time spent busy between two readings, from 0 to 1 across all cores.
    public static func load(from old: CPUTicks, to new: CPUTicks) -> Double {
        // The counters are 32 bit and wrap, so subtract with wrap-around.
        let busy = UInt64(new.user &- old.user) + UInt64(new.system &- old.system) + UInt64(new.nice &- old.nice)
        let total = busy + UInt64(new.idle &- old.idle)
        return total == 0 ? 0 : Double(busy) / Double(total)
    }

    public static func read() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return CPUTicks(user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
    }
}

public enum GPUSampler {
    /// GPU utilisation from 0 to 1, from a graphics driver's `PerformanceStatistics`.
    /// The key is undocumented, so a driver without it yields nil.
    public static func utilization(from statistics: [String: Any]) -> Double? {
        guard let percent = statistics["Device Utilization %"] as? NSNumber else { return nil }
        return min(1, max(0, percent.doubleValue / 100))
    }

    /// The busiest GPU's utilisation, or nil if no driver reports one.
    public static func read() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }
        var busiest: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let property = IORegistryEntryCreateCFProperty(entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)
            if let statistics = property?.takeRetainedValue() as? [String: Any],
               let value = utilization(from: statistics) {
                busiest = max(busiest ?? 0, value)
            }
        }
        return busiest
    }
}

/// The last minute of a reading, one value per second. Nil marks a second with no reading.
public struct MetricsHistory: Equatable, Sendable {
    public static let capacity = 60
    public private(set) var values: [Double?] = []

    public init() {}

    /// Adds a reading that covers `seconds` seconds, dropping the oldest beyond a minute.
    public mutating func append(_ value: Double?, seconds: Int = 1) {
        values.append(contentsOf: repeatElement(value, count: min(max(seconds, 1), Self.capacity)))
        values.removeFirst(max(0, values.count - Self.capacity))
    }
}

/// How fast the runner moves for a given CPU load.
public struct RunnerCadence: Equatable, Sendable {
    /// Load smoothed over the last few seconds, so the runner does not twitch with every spike.
    public private(set) var smoothed: Double = 0
    private var secondsHot: TimeInterval = 0

    public init() {}

    public mutating func update(load: Double, elapsed: TimeInterval) {
        let load = min(1, max(0, load))
        // An exponential average weighting a one second sample at 0.35, whatever the sample spacing.
        let weight = 1 - pow(1 - 0.35, max(elapsed, 0))
        smoothed += (load - smoothed) * weight
        secondsHot = load >= 0.85 ? secondsHot + elapsed : 0
    }

    /// Animation frames per second: a walk at 4 when idle, a sprint at 24 flat out. The
    /// 0.75 power makes low loads visibly different from idle instead of bunching near it.
    public var framesPerSecond: Double { 4 + pow(smoothed, 0.75) * 20 }

    /// Forward lean, from upright when idle to 14 degrees flat out.
    public var leanDegrees: Double { 14 * smoothed }

    /// True once the load has stayed at 85% or more for five seconds.
    public var isHot: Bool { secondsHot >= 5 }
}

/// Samples CPU and GPU load and keeps a minute of history.
@MainActor @Observable
public final class MetricsStore {
    public private(set) var cpu: Double = 0
    public private(set) var gpu: Double?
    public private(set) var cpuHistory = MetricsHistory()
    public private(set) var gpuHistory = MetricsHistory()
    public private(set) var cadence = RunnerCadence()

    private let readCPU: @Sendable () -> CPUTicks?
    private let readGPU: @Sendable () -> Double?
    private var lastTicks: CPUTicks?
    private var task: Task<Void, Never>?

    public init(readCPU: @escaping @Sendable () -> CPUTicks? = CPUSampler.read,
                readGPU: @escaping @Sendable () -> Double? = GPUSampler.read) {
        self.readCPU = readCPU
        self.readGPU = readGPU
        lastTicks = readCPU()
    }

    /// Takes one reading that covers the `elapsed` seconds since the last one.
    public func sample(elapsed: TimeInterval) {
        if let ticks = readCPU() {
            if let lastTicks { cpu = CPUSampler.load(from: lastTicks, to: ticks) }
            lastTicks = ticks
        }
        gpu = readGPU()
        let seconds = Int(elapsed.rounded())
        cpuHistory.append(cpu, seconds: seconds)
        gpuHistory.append(gpu, seconds: seconds)
        cadence.update(load: cpu, elapsed: elapsed)
    }

    /// Samples every second while the card is open and every two seconds while it is closed.
    public func start(expanded: Bool) {
        stop()
        let interval: TimeInterval = expanded ? 1 : 2
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval), tolerance: .seconds(interval / 10))
                if Task.isCancelled { return }
                self?.sample(elapsed: interval)
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }
}
