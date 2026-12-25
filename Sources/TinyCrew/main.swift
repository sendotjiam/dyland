import AppKit
import TinyCrewCore

// `TinyCrew --dump` prints the sessions the island would show, then exits.
if CommandLine.arguments.contains("--dump") {
    let git = GitResolver()
    let store = SessionStore(
        sources: [
            .init(ClaudeCodeProvider(), collapsed: 5, expanded: 2),
            .init(CodexProvider(), collapsed: 5, expanded: 2),
            .init(ProcessProvider(), collapsed: 5, expanded: 2),
            .init(OrcaProvider(), collapsed: 30, expanded: 5),
        ],
        gitInfo: { await git.info(for: $0, maxAge: $1) })
    await store.refreshAll()
    for session in store.sessions {
        let fields: [String] = [
            "\(session.state)", "\(session.agent)", session.repo ?? "-",
            session.worktreeName ?? session.branch ?? "-", session.workLabels.joined(separator: ", "),
            "-> " + Jump.describe(session), session.title ?? "",
        ]
        print(fields.joined(separator: "\t"))
    }
    // One second of load, as the footer would show it.
    let metrics = MetricsStore()
    try? await Task.sleep(for: .seconds(1))
    metrics.sample(elapsed: 1)
    print("CPU \(Int((metrics.cpu * 100).rounded()))%  GPU \(metrics.gpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "n/a")")
    let scanStart = Date()
    let sockets = DevServers.scan()
    let ports = DevServers.ports(from: sockets)
    print("Ports \(ports.isEmpty ? "none" : ports.map { ":\($0)" }.joined(separator: " "))"
          + "  (\(sockets.count) listening sockets, scanned in \(Int(Date().timeIntervalSince(scanStart) * 1000)) ms)")
    let strain = StrainSource.read()
    print("Strain thermal \(strain.thermal), memory \(strain.memoryLow ? "low" : "ok")")
    let power = PowerSource.read()
    print("Power \(power.map { "\($0.onBattery ? "battery" : "charger") \($0.percent)%" } ?? "n/a")")
    exit(0)
}

// A second copy would draw a second island on top of the first.
// "Dyland" is this app's earlier name.
if ProcessScanner.scan(names: ["TinyCrew", "Dyland"]).count > 1 {
    print("Tiny Crew (or Dyland, its earlier name) is already running")
    exit(0)
}

// No Dock icon and no menu bar of its own. Quit from the island's context menu.
setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
// `--expanded` starts with the card pinned open, for looking at it without a pointer.
// `--demo` shows made-up sessions instead of the real ones.
// `--empty` shows no sessions at all, for a look at the island with nothing running.
// `--peeks` shows every kind of alert once, a few seconds apart.
// `--timer 25` starts with a 25 minute timer running.
let island = IslandController(
    startExpanded: CommandLine.arguments.contains("--expanded"),
    demo: CommandLine.arguments.contains("--demo"),
    empty: CommandLine.arguments.contains("--empty"),
    samplePeeks: CommandLine.arguments.contains("--peeks"),
    timerMinutes: CommandLine.arguments.firstIndex(of: "--timer")
        .flatMap { CommandLine.arguments.dropFirst($0 + 1).first }.flatMap(Double.init))
app.run()
