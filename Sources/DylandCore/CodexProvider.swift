import Foundation

/// Codex appends to `sessions/YYYY/MM/DD/rollout-*.jsonl`. Line 1 is `session_meta` with
/// the working directory; the last `task_started` or `task_complete` event gives the state.
/// The file has no pid, so a rollout counts as live only while a `codex` process has its cwd.
public struct CodexProvider: SessionProvider {
    let root: URL
    let liveProcesses: @Sendable () -> [ProcessEntry]
    let now: @Sendable () -> Date

    public init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions"),
                liveProcesses: @escaping @Sendable () -> [ProcessEntry] = { ProcessScanner.scan(names: ["codex"]) },
                now: @escaping @Sendable () -> Date = Date.init) {
        self.root = root
        self.liveProcesses = liveProcesses
        self.now = now
    }

    private struct Rollout {
        var sessionID: String
        var cwd: String
        var modified: Date
        var state: SessionState
    }

    public func snapshot() async -> [AgentSession] {
        // Newest process first, so it pairs with the newest rollout of its directory.
        let processes = liveProcesses().sorted { ($0.startedAt ?? .distantPast) > ($1.startedAt ?? .distantPast) }
        guard !processes.isEmpty else { return [] }
        let oldest = processes.compactMap(\.startedAt).min() ?? now()
        var rollouts = rollouts(since: oldest).sorted { $0.modified > $1.modified }

        return processes.map { process in
            var session = AgentSession(id: "codex:pid:\(process.pid)", agent: .codex, state: .live,
                                       cwd: process.cwd, pid: process.pid, startedAt: process.startedAt)
            if let cwd = process.cwd?.standardizedPath,
               let index = rollouts.firstIndex(where: { $0.cwd == cwd }) {
                let rollout = rollouts.remove(at: index)
                session.id = "codex:" + rollout.sessionID
                session.state = rollout.state
                session.updatedAt = rollout.modified
            }
            return session
        }
    }

    /// Rollouts written to since `start`, looking only in the day directories that can hold them.
    private func rollouts(since start: Date) -> [Rollout] {
        let calendar = Calendar(identifier: .gregorian)
        let fileManager = FileManager.default
        var result: [Rollout] = []
        // One day of slack on each side covers time zone differences in the directory names.
        var day = start.addingTimeInterval(-86_400)
        let end = now().addingTimeInterval(86_400)
        while day <= end {
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            let directory = root.appendingPathComponent(
                String(format: "%04d/%02d/%02d", parts.year!, parts.month!, parts.day!))
            for name in (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? [] where name.hasSuffix(".jsonl") {
                let url = directory.appendingPathComponent(name)
                guard let modified = (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
                      modified >= start.addingTimeInterval(-60),
                      let rollout = read(url, modified: modified) else { continue }
                result.append(rollout)
            }
            day = day.addingTimeInterval(86_400)
        }
        return result
    }

    private func read(_ url: URL, modified: Date) -> Rollout? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        // The first line can be long (it embeds the base instructions), so read until a newline.
        var head = Data()
        while !head.contains(0x0A), head.count < 2_000_000,
              let chunk = try? handle.read(upToCount: 65_536), !chunk.isEmpty {
            head.append(chunk)
        }
        let firstLine = head.prefix { $0 != 0x0A }
        guard let meta = (try? JSONSerialization.jsonObject(with: firstLine)) as? [String: Any],
              meta["type"] as? String == "session_meta",
              let payload = meta["payload"] as? [String: Any],
              let cwd = payload["cwd"] as? String,
              let sessionID = (payload["session_id"] ?? payload["id"]) as? String else { return nil }

        // The state is in the last task event; the tail of the file is enough to find it.
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
        let tail = (try? handle.readToEnd()) ?? Data()
        var state = SessionState.live
        for line in tail.split(separator: 0x0A).reversed() {
            guard let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  event["type"] as? String == "event_msg",
                  let kind = (event["payload"] as? [String: Any])?["type"] as? String else { continue }
            if kind == "task_started" { state = .working; break }
            if kind == "task_complete" { state = .idle; break }
        }
        return Rollout(sessionID: sessionID, cwd: cwd.standardizedPath, modified: modified, state: state)
    }
}
