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

    /// Name short enough to sit beside a repository's.
    var shortName: String {
        switch self {
        case .claudeCode: "Claude"
        case .gemini: "Gemini"
        case .cursorAgent: "Cursor"
        default: displayName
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

    /// After the first line: which agent this is, unless a line already says so, and whether
    /// Orca hosts it. "· Claude · Orca".
    public var originLabel: String? {
        var parts: [String] = []
        if primaryText != agent.displayName, secondaryText != agent.displayName { parts.append(agent.shortName) }
        if orcaSessionID != nil { parts.append("Orca") }
        return parts.isEmpty ? nil : parts.map { "· " + $0 }.joined(separator: " ")
    }

    /// Second line of a row: the Orca worktree, else the branch, else the agent's name.
    public var secondaryText: String { worktreeName ?? branch ?? agent.displayName }

    /// True when the second line is a git branch, which is set in a monospaced face.
    public var secondaryIsBranch: Bool { worktreeName == nil && branch != nil }

    /// Work left in the session's working tree, as words for the end of the second line:
    /// "3 changed", "2 ahead". Empty when there is none.
    public var workLabels: [String] {
        func count(_ value: Int) -> String { value > 99 ? "99+" : "\(value)" }
        var labels: [String] = []
        if changed > 0 { labels.append(count(changed) + " changed") }
        if let ahead, ahead > 0 { labels.append(count(ahead) + " ahead") }
        return labels
    }

    public var accessibilityLabel: String {
        var parts = [agent.displayName, primaryText]
        if secondaryText != agent.displayName { parts.append(secondaryText) }
        parts += workLabels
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
