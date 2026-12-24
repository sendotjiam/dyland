import DylandCore
import Foundation

// `Dyland --dump` prints the sessions the island would show, then exits.
if CommandLine.arguments.contains("--dump") {
    let git = GitResolver()
    let store = SessionStore(
        sources: [
            .init(ClaudeCodeProvider(), collapsed: 5, expanded: 2),
            .init(CodexProvider(), collapsed: 5, expanded: 2),
            .init(ProcessProvider(), collapsed: 5, expanded: 2),
            .init(OrcaProvider(), collapsed: 30, expanded: 5),
        ],
        gitInfo: { await git.info(for: $0) })
    await store.refreshAll()
    for session in store.sessions {
        let fields: [String] = [
            "\(session.state)", "\(session.agent)", session.repo ?? "-",
            session.worktreeName ?? session.branch ?? "-",
            session.orcaSessionID == nil ? "" : "orca", session.title ?? "",
        ]
        print(fields.joined(separator: "\t"))
    }
} else {
    print("Dyland \(DylandCore.version)")
}
