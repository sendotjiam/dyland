import Darwin
import TinyCrewCore
import Foundation

/// Reports when the Mac starts or stops throttling for heat, and when memory runs short.
/// Both arrive as notifications from the system: no timer and no polling.
@MainActor
final class StrainSource {
    var onChange: ((SystemStrain) -> Void)?
    private var memory: DispatchSourceMemoryPressure?
    private var observer: NSObjectProtocol?

    func start() {
        guard memory == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.report() }
        }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.report() }
        }
        source.resume()
        memory = source
    }

    private func report() {
        onChange?(Self.read())
    }

    static func read() -> SystemStrain {
        let thermal: ThermalLevel = switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
        // The kernel's system-wide level: 1 normal, 2 warning, 4 critical.
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        return SystemStrain(thermal: thermal, memoryLow: level >= 2)
    }
}
