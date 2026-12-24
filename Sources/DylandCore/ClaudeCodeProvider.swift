import Foundation

/// Claude Code writes one `<pid>.json` per live session into a `sessions` directory,
/// with the working directory and a `status` of "busy" or "idle" (seen in 2.1.355).
public struct ClaudeCodeProvider: SessionProvider {
    let roots: [URL]
    let isAlive: @Sendable (Int32, Date?) -> Bool

    public init(roots: [URL] = ClaudeCodeProvider.defaultRoots(),
                isAlive: @escaping @Sendable (Int32, Date?) -> Bool = ProcessScanner.isAlive(pid:sessionStartedAt:)) {
        self.roots = roots
        self.isAlive = isAlive
    }

    /// `~/.claude/sessions`, plus the per-profile directories Orca gives the Claude it launches.
    public static func defaultRoots() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let profiles = home.appendingPathComponent("Library/Application Support/orca/claude-profiles")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: profiles.path)) ?? []
        return [home.appendingPathComponent(".claude/sessions")]
            + names.sorted().map { profiles.appendingPathComponent($0).appendingPathComponent("home/sessions") }
    }

    private struct SessionFile: Decodable {
        var pid: Int32
        var sessionId: String?
        var cwd: String?
        var startedAt: Double?
        var updatedAt: Double?
        var status: String?
        var name: String?
    }

    public func snapshot() async -> [AgentSession] {
        var sessions: [AgentSession] = []
        for root in roots {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
            // "<pid>.json" only: a "<pid>.<hash>.key" file sits next to each one.
            for name in names where name.hasSuffix(".json") && name.dropLast(5).allSatisfy(\.isNumber) {
                guard let data = try? Data(contentsOf: root.appendingPathComponent(name)),
                      let file = try? JSONDecoder().decode(SessionFile.self, from: data) else { continue }
                let startedAt = file.startedAt.map { Date(timeIntervalSince1970: $0 / 1000) }
                guard isAlive(file.pid, startedAt) else { continue }
                let state: SessionState = switch file.status {
                case "busy": .working
                case "idle": .idle
                default: .live
                }
                sessions.append(AgentSession(
                    id: "claude:" + (file.sessionId ?? "pid:\(file.pid)"), agent: .claudeCode, state: state,
                    cwd: file.cwd, title: file.name, pid: file.pid, startedAt: startedAt,
                    updatedAt: file.updatedAt.map { Date(timeIntervalSince1970: $0 / 1000) }))
            }
        }
        return sessions
    }
}
