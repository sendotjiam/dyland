import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct CodexProviderTests {
    let root = Fixtures.url("codex/sessions")
    let dec23 = Date(timeIntervalSince1970: 1_798_037_600)  // 2026-12-23T14:53:20Z
    func process(_ pid: Int32, _ cwd: String?) -> ProcessEntry {
        ProcessEntry(pid: pid, parentPID: 1, name: "codex", cwd: cwd, startedAt: dec23)
    }

    @Test func readsStateFromLastTaskEvent() async {
        let live = [process(10, "/Users/dev/code/alpha"), process(11, "/Users/dev/code/beta")]
        let provider = CodexProvider(root: root, liveProcesses: { live }, now: { self.dec23.addingTimeInterval(3600) })
        let sessions = await provider.snapshot().sorted { $0.pid! < $1.pid! }

        #expect(sessions.map(\.state) == [.idle, .working])
        #expect(sessions[0].id == "codex:01a2a364-0000-7000-8000-000000000001")
        #expect(sessions[0].agent == .codex)
        #expect(sessions[1].cwd == "/Users/dev/code/beta")
    }

    @Test func rolloutWithoutLiveProcessIsDropped() async {
        let live = [process(11, "/Users/dev/code/beta")]
        let provider = CodexProvider(root: root, liveProcesses: { live }, now: { self.dec23.addingTimeInterval(3600) })
        #expect(await provider.snapshot().map(\.cwd) == ["/Users/dev/code/beta"])
    }

    @Test func liveProcessWithoutRolloutIsShownAsLive() async {
        let live = [process(12, "/Users/dev/code/unknown")]
        let provider = CodexProvider(root: root, liveProcesses: { live }, now: { self.dec23.addingTimeInterval(3600) })
        let sessions = await provider.snapshot()
        #expect(sessions.map(\.state) == [.live])
        #expect(sessions[0].id == "codex:pid:12")
    }

    @Test func noLiveProcessMeansNoSessions() async {
        let provider = CodexProvider(root: root, liveProcesses: { [] })
        #expect(await provider.snapshot().isEmpty)
    }
}
