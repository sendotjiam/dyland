import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct ClaudeCodeProviderTests {
    let root = Fixtures.url("claude/sessions")

    @Test func mapsStatusAndSkipsUnreadableFiles() async {
        let provider = ClaudeCodeProvider(roots: [root], isAlive: { _, _ in true })
        let sessions = await provider.snapshot().sorted { $0.pid! < $1.pid! }

        // 1004.json is truncated and the .key file is not a session file.
        #expect(sessions.map(\.pid) == [1001, 1002, 1003])
        #expect(sessions.map(\.state) == [.working, .idle, .live])
        #expect(sessions[0].agent == .claudeCode)
        #expect(sessions[0].cwd == "/Users/dev/code/alpha")
        #expect(sessions[0].title == "Add offline mode")
        #expect(sessions[0].id == "claude:11111111-1111-4111-8111-111111111111")
        #expect(sessions[0].startedAt == Date(timeIntervalSince1970: 1798097439.037))
    }

    @Test func dropsDeadProcesses() async {
        let provider = ClaudeCodeProvider(roots: [root], isAlive: { pid, _ in pid == 1002 })
        #expect(await provider.snapshot().map(\.pid) == [1002])
    }

    @Test func readsSeveralRootsAndToleratesMissingOnes() async {
        let missing = URL(fileURLWithPath: "/nonexistent/tiny-crew/sessions")
        let provider = ClaudeCodeProvider(roots: [missing, root], isAlive: { _, _ in true })
        #expect(await provider.snapshot().count == 3)
    }
}
