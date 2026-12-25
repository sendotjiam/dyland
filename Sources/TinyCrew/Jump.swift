import AppKit
import TinyCrewCore

/// Takes the user to a session: its worktree in Orca, or the app the agent runs in.
@MainActor
enum Jump {
    static let orcaBundleID = "com.stablyai.orca"

    static func to(_ session: AgentSession) {
        switch session.jumpTarget {
        case .orcaWorktree(let selector):
            bringForward(NSRunningApplication.runningApplications(withBundleIdentifier: orcaBundleID).first)
            Task { _ = await OrcaProvider.defaultRunner(["worktree", "activate", "--worktree", selector]) }
        case .process(let pid):
            bringForward(owningApp(of: pid))
        case nil:
            break
        }
    }

    /// Where a click would go, for `--dump`.
    static func describe(_ session: AgentSession) -> String {
        switch session.jumpTarget {
        case .orcaWorktree: "Orca worktree"
        case .process(let pid): owningApp(of: pid)?.localizedName ?? "nothing"
        case nil: "nothing"
        }
    }

    /// The nearest ancestor of the process that is an app with a Dock icon: the terminal
    /// or editor the agent was started from, or the agent's own app.
    static func owningApp(of pid: Int32) -> NSRunningApplication? {
        ProcessScanner.lineage(of: pid).lazy
            .compactMap { NSRunningApplication(processIdentifier: $0) }
            .first { $0.activationPolicy == .regular }
    }

    /// Opening an app that is already running brings it to the front. Unlike
    /// `NSRunningApplication.activate`, this works from an app that is not itself active.
    private static func bringForward(_ app: NSRunningApplication?) {
        guard let url = app?.bundleURL else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}
