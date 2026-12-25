import TinyCrewCore
import Foundation

/// Made-up sessions for `TinyCrew --demo`: screenshots and a look at every state without
/// having five agents running.
struct DemoProvider: SessionProvider {
    func snapshot() async -> [AgentSession] {
        let now = Date()
        func row(_ id: Int, _ agent: AgentKind, _ state: SessionState, _ repo: String, _ branch: String,
                 _ title: String, minutes: Double) -> AgentSession {
            var session = AgentSession(id: "demo:\(id)", agent: agent, state: state, title: title,
                                       startedAt: now.addingTimeInterval(-minutes * 60), updatedAt: now,
                                       repo: repo, branch: branch)
            // Some rows carry work left behind, some none.
            session.changed = [4, 11, 2, 0, 0][id - 1]
            session.ahead = [nil, 3, nil, nil, 1][id - 1]
            return session
        }
        return [
            row(1, .claudeCode, .needsInput, "atlas-api", "fix/token-refresh", "Allow running the migration?", minutes: 12),
            row(2, .codex, .working, "atlas-web", "feat/checkout", "Rebuild the checkout form", minutes: 47),
            row(3, .aider, .live, "dotfiles", "main", "", minutes: 3),
            row(4, .gemini, .live, "notebooks", "main", "", minutes: 95),
            row(5, .claudeCode, .idle, "atlas-ios", "release/2.4", "Fix the flaky snapshot tests", minutes: 130),
        ]
    }
}
