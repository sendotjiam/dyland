import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct CPUSamplerTests {
    @Test func loadIsBusyShareOfTheInterval() {
        let old = CPUTicks(user: 100, system: 50, idle: 800, nice: 0)
        let new = CPUTicks(user: 130, system: 60, idle: 860, nice: 0)
        #expect(CPUSampler.load(from: old, to: new) == 0.4)
        #expect(CPUSampler.load(from: old, to: old) == 0)
    }

    @Test func countersThatWrapStillGiveTheRightLoad() {
        let old = CPUTicks(user: .max - 9, system: 0, idle: .max - 29, nice: 0)
        let new = CPUTicks(user: 10, system: 0, idle: 30, nice: 0)   // +20 busy, +60 idle
        #expect(CPUSampler.load(from: old, to: new) == 0.25)
    }

    @Test func liveReadingsAreInRange() async throws {
        let first = try #require(CPUSampler.read())
        try await Task.sleep(for: .milliseconds(200))
        let load = CPUSampler.load(from: first, to: try #require(CPUSampler.read()))
        #expect((0...1).contains(load))
    }
}

@Suite struct GPUSamplerTests {
    @Test func readsTheDriverStatistic() {
        #expect(GPUSampler.utilization(from: ["Device Utilization %": 40, "Tiler Utilization %": 12]) == 0.4)
        #expect(GPUSampler.utilization(from: ["Device Utilization %": 250]) == 1)
        #expect(GPUSampler.utilization(from: [:]) == nil)
        #expect(GPUSampler.utilization(from: ["Device Utilization %": "n/a"]) == nil)
    }

    @Test func liveReadingIsInRangeOnThisMac() throws {
        #expect((0...1).contains(try #require(GPUSampler.read())))
    }
}

@Suite struct MetricsHistoryTests {
    @Test func keepsTheLastMinute() {
        var history = MetricsHistory()
        for value in 0..<70 { history.append(Double(value)) }
        #expect(history.values.count == 60)
        #expect(history.values.first == 10)
        #expect(history.values.last == 69)
    }

    @Test func aReadingCanCoverSeveralSeconds() {
        var history = MetricsHistory()
        history.append(0.5, seconds: 2)
        history.append(nil)
        #expect(history.values == [0.5, 0.5, nil])
        history.append(1, seconds: 500)
        #expect(history.values.count == 60)
    }
}

@Suite struct RunnerCadenceTests {
    func settled(at load: Double) -> RunnerCadence {
        var cadence = RunnerCadence()
        for _ in 0..<100 { cadence.update(load: load, elapsed: 1) }
        return cadence
    }

    @Test func frameRateFollowsTheDesignCurve() {
        #expect(settled(at: 0).framesPerSecond == 4)
        #expect(abs(settled(at: 0.25).framesPerSecond - 11.07) < 0.01)
        #expect(abs(settled(at: 0.5).framesPerSecond - 15.89) < 0.01)
        #expect(abs(settled(at: 1).framesPerSecond - 24) < 0.001)
        #expect(abs(settled(at: 7).framesPerSecond - 24) < 0.001)
        #expect(settled(at: -3).framesPerSecond == 4)
        #expect(abs(settled(at: 1).leanDegrees - 14) < 0.001)
    }

    @Test func loadIsSmoothed() {
        var cadence = RunnerCadence()
        cadence.update(load: 1, elapsed: 1)
        #expect(abs(cadence.smoothed - 0.35) < 1e-9)
        // One two-second sample moves it as far as two one-second samples.
        var two = RunnerCadence()
        two.update(load: 1, elapsed: 2)
        cadence.update(load: 1, elapsed: 1)
        #expect(abs(two.smoothed - cadence.smoothed) < 1e-9)
    }

    @Test func turnsHotOnlyAfterFiveSecondsOfHighLoad() {
        var cadence = RunnerCadence()
        cadence.update(load: 0.9, elapsed: 2)
        cadence.update(load: 0.9, elapsed: 2)
        #expect(!cadence.isHot)
        cadence.update(load: 0.9, elapsed: 2)
        #expect(cadence.isHot)
        cadence.update(load: 0.5, elapsed: 2)
        #expect(!cadence.isHot)
    }
}

@MainActor @Suite struct MetricsStoreTests {
    @Test func samplesBothAndKeepsHistory() {
        final class Ticks: @unchecked Sendable { var value = CPUTicks(user: 0, system: 0, idle: 0, nice: 0) }
        let ticks = Ticks()
        let store = MetricsStore(readCPU: { ticks.value }, readGPU: { 0.3 })
        ticks.value = CPUTicks(user: 50, system: 0, idle: 50, nice: 0)
        store.sample(elapsed: 2)

        #expect(store.cpu == 0.5)
        #expect(store.gpu == 0.3)
        #expect(store.cpuHistory.values == [0.5, 0.5])
        #expect(store.gpuHistory.values == [0.3, 0.3])
        #expect(store.cadence.smoothed > 0)
    }

    @Test func missingGPUReadingIsRecordedAsAGap() {
        let store = MetricsStore(readCPU: { nil }, readGPU: { nil })
        store.sample(elapsed: 1)
        #expect(store.gpu == nil)
        #expect(store.gpuHistory.values == [nil])
        #expect(store.cpu == 0)
    }
}

@Suite struct StriderPosesTests {
    @Test func sixDistinctPosesThatLoop() throws {
        func pixels(_ frame: Int) throws -> Data {
            try #require(StriderPoses.image(frame: frame)?.dataProvider?.data) as Data
        }
        #expect(try Set((0..<StriderPoses.frameCount).map(pixels)).count == 6)
        #expect(try pixels(6) == pixels(0))
    }

    @Test func nothingIsCutOffAtTheEdges() throws {
        for frame in 0..<StriderPoses.frameCount {
            let image = try #require(StriderPoses.image(frame: frame))
            #expect(image.width == 36 && image.height == 28)
            let data = try #require(image.dataProvider?.data) as Data
            func alpha(_ x: Int, _ y: Int) -> UInt8 { data[y * image.bytesPerRow + x * 4 + 3] }
            #expect((0..<36).allSatisfy { alpha($0, 0) == 0 && alpha($0, 27) == 0 })
            #expect((0..<28).allSatisfy { alpha(0, $0) == 0 && alpha(35, $0) == 0 })
        }
    }
}
