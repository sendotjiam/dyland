import Foundation

/// Sessions hosted by Orca, read through `orca agent list`. Orca reports state itself,
/// including "blocked" and "waiting", which both mean the agent needs a person.
///
/// `orca worktree list` is deliberately not called: it would double the cost of every
/// refresh for the branch (which git gives) and the pull request number.
public struct OrcaProvider: SessionProvider {
    /// Runs the Orca CLI with the given arguments and returns its standard output.
    public typealias Runner = @Sendable ([String]) async -> String?

    /// Runs the installed Orca CLI.
    public static let defaultRunner: Runner = {
        await Shell.run("/Applications/Orca.app/Contents/Resources/bin/orca", $0)
    }
    let run: Runner
    let isRunning: @Sendable () -> Bool

    /// A CLI call costs about 0.2 s of CPU, so nothing is spawned unless Orca is running.
    public init(run: @escaping Runner = OrcaProvider.defaultRunner,
                isRunning: @escaping @Sendable () -> Bool = { ProcessScanner.isRunning(pathContaining: "/Orca.app/Contents/MacOS/") }) {
        self.run = run
        self.isRunning = isRunning
    }

    private struct Envelope<Result: Decodable>: Decodable { var result: Result }
    private struct Agents: Decodable { var agents: [Agent] }
    private struct Agent: Decodable {
        var orcaSessionId: String
        var agent: String?
        var state: String?
        var worktreeId: String?
        var workspace: String?
        var repo: String?
        var title: String?
        var updatedAt: Double?
    }

    public func snapshot() async -> [AgentSession] {
        guard isRunning(), let text = await run(["agent", "list", "--json"]),
              let agents = try? JSONDecoder().decode(Envelope<Agents>.self, from: Data(text.utf8)).result.agents
        else { return [] }

        return agents.map { agent in
            // A worktree id is "<repo id>::<absolute path>", or "folder:<id>" for a chat outside any repo.
            let path = agent.worktreeId?.range(of: "::").map { String(agent.worktreeId![$0.upperBound...]) }
            let state: SessionState = switch agent.state {
            case "working": .working
            case "blocked", "waiting": .needsInput
            case "done": .idle
            default: .live
            }
            let kind: AgentKind = switch agent.agent {
            case "claude": .claudeCode
            case "codex": .codex
            case "gemini": .gemini
            case "opencode": .opencode
            case "aider": .aider
            case "cursor": .cursorAgent
            case "antigravity": .antigravity
            default: .other
            }
            return AgentSession(
                id: "orca:" + agent.orcaSessionId, agent: kind, state: state,
                cwd: path, title: agent.title,
                updatedAt: agent.updatedAt.map { Date(timeIntervalSince1970: $0 / 1000) },
                repo: agent.repo, worktreeName: agent.workspace,
                orcaSessionID: agent.orcaSessionId, orcaWorktreeID: agent.worktreeId)
        }
    }
}
