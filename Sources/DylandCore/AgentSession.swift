import Foundation

/// Which agent a session belongs to.
public enum AgentKind: String, Sendable, CaseIterable {
    case claudeCode, codex, gemini, opencode, aider, cursorAgent, antigravity, other
}

/// Session state, ordered by how much it wants the user's attention.
public enum SessionState: Int, Sendable, Comparable {
    /// The agent is blocked on a person (a permission prompt or a question).
    case needsInput
    case working
    /// The process is running but the agent does not report what it is doing.
    case live
    case idle

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One agent session, as shown in a row of the island.
public struct AgentSession: Sendable, Equatable, Identifiable {
    /// Stable across refreshes, prefixed by its source: `claude:`, `codex:`, `proc:` or `orca:`.
    public var id: String
    public var agent: AgentKind
    public var state: SessionState
    public var cwd: String?
    public var title: String?
    /// Nil for sessions known only through Orca.
    public var pid: Int32?
    public var startedAt: Date?
    public var updatedAt: Date?
    public var repo: String?
    public var branch: String?
    public var worktreeName: String?
    /// Set when Orca hosts the session.
    public var orcaSessionID: String?
    /// Orca's id for the session's worktree: "<repo id>::<path>", or "folder:<id>".
    public var orcaWorktreeID: String?
    /// Paths with uncommitted changes in the session's working tree.
    public var changed = 0
    /// Commits not yet on the upstream branch. Nil when there is no upstream.
    public var ahead: Int?

    public init(id: String, agent: AgentKind, state: SessionState, cwd: String? = nil, title: String? = nil,
                pid: Int32? = nil, startedAt: Date? = nil, updatedAt: Date? = nil, repo: String? = nil,
                branch: String? = nil, worktreeName: String? = nil,
                orcaSessionID: String? = nil, orcaWorktreeID: String? = nil) {
        self.id = id
        self.agent = agent
        self.state = state
        self.cwd = cwd
        self.title = title
        self.pid = pid
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.repo = repo
        self.branch = branch
        self.worktreeName = worktreeName
        self.orcaSessionID = orcaSessionID
        self.orcaWorktreeID = orcaWorktreeID
    }
}

/// Where a click on a session's row should take the user.
public enum JumpTarget: Equatable, Sendable {
    /// A worktree in Orca, as a selector for `orca worktree activate --worktree`.
    case orcaWorktree(selector: String)
    /// The app that owns this process: a terminal, an editor, or the agent's own app.
    case process(pid: Int32)
}

extension AgentSession {
    public var jumpTarget: JumpTarget? {
        if let id = orcaWorktreeID {
            // Folder ids are already selectors; repo worktree ids take an "id:" prefix.
            return .orcaWorktree(selector: id.hasPrefix("folder:") ? id : "id:" + id)
        }
        return pid.map { .process(pid: $0) }
    }
}

/// A source of sessions. A provider that cannot read its source returns an empty list.
public protocol SessionProvider: Sendable {
    func snapshot() async -> [AgentSession]
}
