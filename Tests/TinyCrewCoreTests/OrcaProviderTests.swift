import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct OrcaProviderTests {
    static func fixtureRunner(_ args: [String]) async -> String? {
        args == ["agent", "list", "--json"] ? Fixtures.text("orca/agent-list.json") : nil
    }

    @Test func mapsAgentsToSessions() async throws {
        let provider = OrcaProvider(run: Self.fixtureRunner, isRunning: { true })
        let sessions = await provider.snapshot()
        #expect(sessions.count == 5)

        let first = sessions[0]
        #expect(first.id == "orca:a0000000-0000-4000-8000-000000000001")
        #expect(first.agent == .claudeCode)
        #expect(first.state == .working)
        #expect(first.cwd == "/Users/dev/code/alpha")
        #expect(first.repo == "alpha")
        // The branch is left for git to fill in.
        #expect(first.branch == nil)
        #expect(first.worktreeName == "main")
        #expect(first.title == "Add offline mode")
        #expect(first.orcaSessionID == "a0000000-0000-4000-8000-000000000001")
        #expect(first.jumpTarget == .orcaWorktree(selector: "id:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa::/Users/dev/code/alpha"))
        #expect(first.updatedAt == Date(timeIntervalSince1970: 1798131046.057))

        // blocked and waiting both mean the agent needs a person.
        #expect(sessions[1].state == .needsInput)
        #expect(sessions[1].agent == .codex)
        #expect(sessions[1].cwd == "/Users/dev/orca/workspaces/alpha/rail-data")
        #expect(sessions[1].worktreeName == "rail-data")
        #expect(sessions[2].state == .needsInput)

        // A chat that is not tied to a repo.
        #expect(sessions[3].agent == .antigravity)
        #expect(sessions[3].state == .idle)
        #expect(sessions[3].cwd == nil)
        #expect(sessions[3].jumpTarget == .orcaWorktree(selector: "folder:bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"))
        #expect(sessions[3].worktreeName == "Design notes")
    }

    @Test func failuresYieldNoSessions() async {
        #expect(await OrcaProvider(run: { _ in nil }, isRunning: { true }).snapshot().isEmpty)
        #expect(await OrcaProvider(run: { _ in "not json" }, isRunning: { true }).snapshot().isEmpty)
    }

    @Test func doesNotSpawnWhenOrcaIsNotRunning() async {
        let provider = OrcaProvider(run: { _ in Issue.record("must not run"); return nil }, isRunning: { false })
        #expect(await provider.snapshot().isEmpty)
    }
}
