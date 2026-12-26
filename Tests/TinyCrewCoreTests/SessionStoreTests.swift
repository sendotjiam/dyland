import Foundation
import Testing
@testable import TinyCrewCore

func session(_ id: String, _ agent: AgentKind = .claudeCode, _ state: SessionState = .idle,
             cwd: String? = nil, pid: Int32? = nil, started: TimeInterval? = nil, updated: TimeInterval? = nil,
             orca: String? = nil, worktree: String? = nil) -> AgentSession {
    // Orca rows carry a worktree id; "wt:<cwd>" stands in for one here.
    AgentSession(id: id, agent: agent, state: state, cwd: cwd, title: nil, pid: pid,
                 startedAt: started.map(Date.init(timeIntervalSince1970:)),
                 updatedAt: updated.map(Date.init(timeIntervalSince1970:)),
                 worktreeName: worktree, orcaSessionID: orca,
                 orcaWorktreeID: orca == nil ? nil : "wt:" + (cwd ?? "none"))
}

@Suite struct SessionMergeTests {
    let now = Date(timeIntervalSince1970: 10_000)

    @Test func orcaRowAndLocalSessionCollapseIntoOne() {
        let local = session("claude:1", .claudeCode, .working, cwd: "/code/alpha/", pid: 7, started: 9_000)
        let orca = session("orca:a", .claudeCode, .idle, cwd: "/code/alpha", updated: 9_990, orca: "a", worktree: "main")
        let merged = SessionMerge.merge([[local], [orca]], now: now)

        #expect(merged.count == 1)
        #expect(merged[0].id == "claude:1")
        #expect(merged[0].pid == 7)
        #expect(merged[0].worktreeName == "main")
        #expect(merged[0].orcaSessionID == "a")
        // A merged row jumps through Orca, not to the bare process.
        #expect(merged[0].jumpTarget == .orcaWorktree(selector: "id:wt:/code/alpha"))
        #expect(local.jumpTarget == .process(pid: 7))
        // The local session file is fresher than Orca's 30 s poll.
        #expect(merged[0].state == .working)
    }

    @Test func orcaNeedsInputWinsOverLocalState() {
        let local = session("claude:1", .claudeCode, .working, cwd: "/code/alpha", pid: 7)
        let orca = session("orca:a", .claudeCode, .needsInput, cwd: "/code/alpha", updated: 9_990, orca: "a")
        #expect(SessionMerge.merge([[local], [orca]], now: now).map(\.state) == [.needsInput])
    }

    @Test func differentAgentsInTheSameFolderStaySeparate() {
        let local = session("codex:1", .codex, .working, cwd: "/code/alpha", pid: 7)
        let orca = session("orca:a", .claudeCode, .working, cwd: "/code/alpha", updated: 9_990, orca: "a")
        #expect(SessionMerge.merge([[local], [orca]], now: now).count == 2)
    }

    @Test func twoChatsInOneWorktreePairByMostRecent() {
        let older = session("claude:old", cwd: "/code/alpha", pid: 1, started: 1_000, updated: 8_000)
        let newer = session("claude:new", cwd: "/code/alpha", pid: 2, started: 2_000, updated: 9_000)
        let orcaOld = session("orca:o", cwd: "/code/alpha", updated: 8_100, orca: "o")
        let orcaNew = session("orca:n", cwd: "/code/alpha", updated: 9_100, orca: "n")
        let merged = SessionMerge.merge([[older, newer], [orcaOld, orcaNew]], now: now)
        #expect(merged.count == 2)
        #expect(merged.first { $0.id == "claude:new" }?.orcaSessionID == "n")
        #expect(merged.first { $0.id == "claude:old" }?.orcaSessionID == "o")
    }

    @Test func staleFinishedOrcaChatsAreHidden() {
        let recent = session("orca:r", .antigravity, .idle, updated: 10_000 - 60, orca: "r")
        let stale = session("orca:s", .antigravity, .idle, updated: 10_000 - 3_600, orca: "s")
        let staleButWaiting = session("orca:w", .codex, .needsInput, updated: 10_000 - 3_600, orca: "w")
        let idleWithProcess = session("claude:1", .claudeCode, .idle, cwd: "/x", pid: 5, updated: 10_000 - 1_800)
        let ids = SessionMerge.merge([[recent, stale, staleButWaiting, idleWithProcess]], now: now).map(\.id)
        #expect(Set(ids) == ["orca:r", "orca:w", "claude:1"])
    }

    @Test func sessionsIdleForOverAnHourAreHiddenUntilTheyWake() {
        func ids(_ state: SessionState, idleFor age: TimeInterval) -> [String] {
            let local = session("claude:1", .claudeCode, state, cwd: "/x", pid: 5, started: 1, updated: 10_000 - age)
            return SessionMerge.merge([[local]], now: now).map(\.id)
        }
        #expect(ids(.idle, idleFor: 3_600) == ["claude:1"])
        #expect(ids(.idle, idleFor: 3_601).isEmpty)
        for state in [SessionState.needsInput, .working, .live] {
            #expect(ids(state, idleFor: 9_000) == ["claude:1"])
        }
        #expect(ids(.working, idleFor: 0) == ["claude:1"])
        // Started long ago, but nothing says how long it has been idle.
        let undated = session("claude:2", pid: 6, started: 1)
        #expect(SessionMerge.merge([[undated]], now: now).count == 1)
    }

    @Test func aLongIdleSessionTakesItsOrcaRowWithIt() {
        let local = session("claude:1", cwd: "/x", pid: 5, updated: 10_000 - 7_200)
        let done = session("orca:a", cwd: "/x", updated: 10_000 - 7_200, orca: "a")
        let waiting = session("orca:a", .claudeCode, .needsInput, cwd: "/x", updated: 10_000 - 7_200, orca: "a")
        #expect(SessionMerge.merge([[local], [done]], now: now).isEmpty)
        #expect(SessionMerge.merge([[local], [waiting]], now: now).map(\.state) == [.needsInput])
    }

    @Test func sortsByStateThenNewest() {
        let list = [
            session("idle", .claudeCode, .idle, pid: 1, started: 5),
            session("live", .gemini, .live, pid: 2, started: 5),
            session("work-old", .claudeCode, .working, pid: 3, started: 1),
            session("work-new", .claudeCode, .working, pid: 4, started: 9),
            session("input", .codex, .needsInput, pid: 5, started: 1),
        ]
        #expect(SessionMerge.merge([list], now: now).map(\.id) == ["input", "work-new", "work-old", "live", "idle"])
    }

    @Test func duplicateIdsCollapse() {
        let a = session("claude:1", pid: 1)
        #expect(SessionMerge.merge([[a], [a]], now: now).count == 1)
    }
}

@MainActor @Suite struct SessionStoreTests {
    @Test func refreshMergesProvidersAndAddsGitInfo() async {
        let local = FakeProvider(sessions: [session("claude:1", .claudeCode, .working, cwd: "/code/alpha", pid: 7)])
        let orca = FakeProvider(sessions: [session("orca:a", .claudeCode, .idle, cwd: "/code/alpha",
                                                   updated: Date().timeIntervalSince1970, orca: "a", worktree: "main")])
        let store = SessionStore(
            sources: [.init(local, collapsed: 5, expanded: 2), .init(orca, collapsed: 30, expanded: 5)],
            gitInfo: { cwd, _ in
                GitInfo(root: cwd, repoName: "alpha", branch: "feat/x", isLinkedWorktree: false, changed: 3, ahead: 1)
            })
        await store.refreshAll()

        #expect(store.sessions.count == 1)
        #expect(store.sessions[0].worktreeName == "main")
        #expect(store.sessions[0].repo == "alpha")
        #expect(store.sessions[0].branch == "feat/x")
        #expect(store.sessions[0].changed == 3)
        #expect(store.sessions[0].ahead == 1)
    }

    @Test func countsAreAddedEvenWhenRepoAndBranchAreAlreadyKnown() async {
        var known = session("orca:a", .claudeCode, .working, cwd: "/code/alpha", updated: Date().timeIntervalSince1970, orca: "a")
        known.repo = "from-orca"
        known.branch = "orca-branch"
        let store = SessionStore(
            sources: [.init(FakeProvider(sessions: [known]), collapsed: 30, expanded: 5)],
            gitInfo: { cwd, _ in
                GitInfo(root: cwd, repoName: "alpha", branch: "feat/x", isLinkedWorktree: false, changed: 2, ahead: nil)
            })
        await store.refreshAll()
        #expect(store.sessions[0].repo == "from-orca")
        #expect(store.sessions[0].branch == "orca-branch")
        #expect(store.sessions[0].changed == 2)
        #expect(store.sessions[0].ahead == nil)
    }

    @Test func frozenOrderSurvivesAStateChange() async {
        final class Box: @unchecked Sendable { var list: [AgentSession] = [] }
        struct BoxProvider: SessionProvider { let box: Box; func snapshot() async -> [AgentSession] { box.list } }
        let box = Box()
        box.list = [session("a", .claudeCode, .working, pid: 1, started: 2), session("b", .claudeCode, .idle, pid: 2, started: 1)]
        let store = SessionStore(sources: [.init(BoxProvider(box: box), collapsed: 5, expanded: 2)], gitInfo: { _, _ in nil })
        await store.refreshAll()
        #expect(store.sessions.map(\.id) == ["a", "b"])

        store.freezeOrder = true
        box.list = [session("a", .claudeCode, .idle, pid: 1, started: 2),
                    session("b", .claudeCode, .needsInput, pid: 2, started: 1),
                    session("c", .codex, .needsInput, pid: 3, started: 3)]
        await store.refreshAll()
        // Rows keep their place, badges update, new rows go to the end.
        #expect(store.sessions.map(\.id) == ["a", "b", "c"])
        #expect(store.sessions.map(\.state) == [.idle, .needsInput, .needsInput])

        store.freezeOrder = false
        await store.refreshAll()
        #expect(store.sessions.map(\.id) == ["c", "b", "a"])
    }
}
