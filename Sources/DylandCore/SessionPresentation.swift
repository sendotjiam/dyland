import Foundation

extension AgentKind {
    public var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        case .opencode: "opencode"
        case .aider: "aider"
        case .cursorAgent: "Cursor Agent"
        case .antigravity: "Antigravity"
        case .other: "Agent"
        }
    }

    /// Two letters that stand in for a logo.
    public var monogram: String {
        switch self {
        case .claudeCode: "CC"
        case .codex: "CX"
        case .gemini: "GM"
        case .opencode: "OC"
        case .aider: "AD"
        case .cursorAgent: "CU"
        case .antigravity: "AG"
        case .other: "AI"
        }
    }
}

extension SessionState {
    public var word: String {
        switch self {
        case .needsInput: "Input"
        case .working: "Working"
        case .live: "Live"
        case .idle: "Idle"
        }
    }
}

extension AgentSession {
    /// First line of a row: the repository, or the chat title when there is none.
    public var primaryText: String { repo ?? title ?? agent.displayName }

    /// Second line of a row: the Orca worktree, else the branch, else the agent's name.
    public var secondaryText: String { worktreeName ?? branch ?? agent.displayName }

    /// True when the second line is a git branch, which is set in a monospaced face.
    public var secondaryIsBranch: Bool { worktreeName == nil && branch != nil }

    public var accessibilityLabel: String {
        var parts = [agent.displayName, primaryText]
        if secondaryText != agent.displayName { parts.append(secondaryText) }
        parts.append(state.word)
        return parts.joined(separator: ", ")
    }
}

public enum SessionPresentation {
    /// Coarse elapsed time: "<1m", "14m", "2h 05m". Never seconds, so it does not tick.
    public static func elapsed(since start: Date?, now: Date) -> String {
        guard let start else { return "" }
        let minutes = max(0, Int(now.timeIntervalSince(start))) / 60
        if minutes < 1 { return "<1m" }
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h " + String(format: "%02dm", minutes % 60)
    }

    /// The most urgent state among the sessions, shown beside the count when collapsed.
    public static func rollup(_ sessions: [AgentSession]) -> SessionState? {
        sessions.map(\.state).min()
    }

    public static func countLabel(_ count: Int) -> String {
        count > 9 ? "9+" : "\(count)"
    }

    /// One line for the open card's header, naming the most urgent thing.
    public static func summary(_ sessions: [AgentSession]) -> String {
        let waiting = sessions.filter { $0.state == .needsInput }.count
        let working = sessions.filter { $0.state == .working }.count
        if waiting > 0 { return "\(waiting) need\(waiting == 1 ? "s" : "") input" }
        if working > 0 { return "\(working) working" }
        return sessions.isEmpty ? "No sessions" : "\(sessions.count) active"
    }
}
