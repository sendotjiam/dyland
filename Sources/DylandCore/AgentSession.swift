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
    /// Set when Orca hosts the session, which makes it a jump target.
    public var orcaSessionID: String?

    public init(id: String, agent: AgentKind, state: SessionState, cwd: String? = nil, title: String? = nil,
                pid: Int32? = nil, startedAt: Date? = nil, updatedAt: Date? = nil, repo: String? = nil,
                branch: String? = nil, worktreeName: String? = nil,
                orcaSessionID: String? = nil) {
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
    }
}

/// A source of sessions. A provider that cannot read its source returns an empty list.
public protocol SessionProvider: Sendable {
    func snapshot() async -> [AgentSession]
}
