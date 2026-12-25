import AppKit
import DylandCore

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
            "-> " + Jump.describe(session), session.title ?? "",
        ]
        print(fields.joined(separator: "\t"))
    }
    // One second of load, as the footer would show it.
    let metrics = MetricsStore()
    try? await Task.sleep(for: .seconds(1))
    metrics.sample(elapsed: 1)
    print("CPU \(Int((metrics.cpu * 100).rounded()))%  GPU \(metrics.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a")")
    exit(0)
}

// A second copy would draw a second island on top of the first.
if ProcessScanner.scan(names: ["Dyland"]).count > 1 {
    print("Dyland is already running")
    exit(0)
}

// No Dock icon and no menu bar of its own. Quit from the island's context menu.
setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
// `--expanded` starts with the card pinned open, for looking at it without a pointer.
// `--demo` shows made-up sessions instead of the real ones.
let island = IslandController(
    startExpanded: CommandLine.arguments.contains("--expanded"),
    demo: CommandLine.arguments.contains("--demo"))
app.run()
