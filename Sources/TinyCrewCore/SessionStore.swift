import Foundation
import Observation

public enum SessionMerge {
    /// Combines the providers' lists into the rows to show.
    ///
    /// - A session Orca hosts shows up twice, once from Orca and once from the agent's own
    ///   files. Orca exposes no pid, so the two are paired on agent and directory, most
    ///   recently updated first.
    /// - A finished Orca chat with no process behind it is hidden once it is `staleAfter` old.
    /// - An idle session whose process is still running is hidden after `asleepAfter`: Claude.app
    ///   keeps one process per chat for days. It shows again as soon as it is prompted.
    public static func merge(_ lists: [[AgentSession]], now: Date, staleAfter: TimeInterval = 900,
                             asleepAfter: TimeInterval = 3_600) -> [AgentSession] {
        var seen = Set<String>()
        let all = lists.joined().filter { seen.insert($0.id).inserted }
        let recency: (AgentSession) -> Date = { $0.updatedAt ?? $0.startedAt ?? .distantPast }

        var local = all.filter { !$0.id.hasPrefix("orca:") }.sorted { recency($0) > recency($1) }
        let orca = all.filter { $0.id.hasPrefix("orca:") }.sorted { recency($0) > recency($1) }
        var paired = Set<String>()
        var unpaired: [AgentSession] = []

        for row in orca {
            let match = local.firstIndex {
                !paired.contains($0.id) && $0.agent == row.agent
                    && $0.cwd != nil && $0.cwd?.standardizedPath == row.cwd?.standardizedPath
            }
            guard let match else {
                unpaired.append(row)
                continue
            }
            paired.insert(local[match].id)
            // The agent's own file is fresher than Orca's poll, except that only Orca knows
            // when the agent is waiting on a person.
            if row.state == .needsInput { local[match].state = .needsInput }
            local[match].orcaSessionID = row.orcaSessionID
            local[match].orcaWorktreeID = row.orcaWorktreeID
            local[match].worktreeName = row.worktreeName
            local[match].repo = row.repo ?? local[match].repo
            local[match].branch = row.branch ?? local[match].branch
            local[match].title = row.title ?? local[match].title
        }

        unpaired.removeAll { $0.state == .idle && now.timeIntervalSince(recency($0)) > staleAfter }
        // Without an update time there is no telling how long it has been idle, so it stays.
        local.removeAll { $0.state == .idle && now.timeIntervalSince($0.updatedAt ?? now) > asleepAfter }
        return sorted(local + unpaired)
    }

    /// Most urgent state first, then newest.
    public static func sorted(_ sessions: [AgentSession]) -> [AgentSession] {
        sessions.sorted {
            if $0.state != $1.state { return $0.state < $1.state }
            let a = $0.startedAt ?? $0.updatedAt ?? .distantPast
            let b = $1.startedAt ?? $1.updatedAt ?? .distantPast
            return a != b ? a > b : $0.id < $1.id
        }
    }
}

/// Holds the current sessions and keeps them fresh from a set of providers.
@MainActor @Observable
public final class SessionStore {
    /// A provider and how often to ask it, in seconds, while the island is collapsed or expanded.
    public struct Source: Sendable {
        let provider: any SessionProvider
        let collapsed: TimeInterval
        let expanded: TimeInterval

        public init(_ provider: any SessionProvider, collapsed: TimeInterval, expanded: TimeInterval) {
            self.provider = provider
            self.collapsed = collapsed
            self.expanded = expanded
        }
    }

    public private(set) var sessions: [AgentSession] = []
    /// While true, rows keep their position and only their contents change, so a row
    /// never moves out from under the pointer.
    public var freezeOrder = false

    private let sources: [Source]
    /// While the card is open, pending work is looked up again once it is this old, in seconds.
    static let openGitMaxAge: TimeInterval = 10

    /// Git facts for a directory. The second argument is the oldest answer that will do, nil for any.
    private let gitInfo: @Sendable (String, TimeInterval?) async -> GitInfo?
    private var latest: [[AgentSession]]
    private var tasks: [Task<Void, Never>] = []
    private var isExpanded = false

    public init(sources: [Source], gitInfo: @escaping @Sendable (String, TimeInterval?) async -> GitInfo?) {
        self.sources = sources
        self.gitInfo = gitInfo
        self.latest = Array(repeating: [], count: sources.count)
    }

    /// Asks every provider once and publishes the result.
    public func refreshAll() async {
        for index in sources.indices {
            latest[index] = await sources[index].provider.snapshot()
        }
        await publish()
    }

    /// Starts, or restarts, one refresh loop per provider. Each loop refreshes at once and
    /// then at the interval for the given mode, so calling this on expand gives fresh data.
    public func start(expanded: Bool) {
        stop()
        isExpanded = expanded
        tasks = sources.indices.map { index in
            Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    let source = self.sources[index]
                    let result = await source.provider.snapshot()
                    if Task.isCancelled { return }
                    self.latest[index] = result
                    await self.publish()
                    let interval = self.isExpanded ? source.expanded : source.collapsed
                    try? await Task.sleep(for: .seconds(interval), tolerance: .seconds(interval / 10))
                }
            }
        }
    }

    /// Switches the running loops back to their collapsed intervals without refreshing now.
    public func collapse() {
        isExpanded = false
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
    }

    private func publish() async {
        var merged = SessionMerge.merge(latest, now: Date())
        let maxAge = isExpanded ? Self.openGitMaxAge : nil
        for index in merged.indices {
            guard let cwd = merged[index].cwd, let info = await gitInfo(cwd, maxAge) else { continue }
            merged[index].repo = merged[index].repo ?? info.repoName
            merged[index].branch = merged[index].branch ?? info.branch
            merged[index].changed = info.changed
            merged[index].ahead = info.ahead
        }
        if freezeOrder {
            let fresh = Dictionary(uniqueKeysWithValues: merged.map { ($0.id, $0) })
            let known = Set(sessions.map(\.id))
            merged = sessions.compactMap { fresh[$0.id] } + merged.filter { !known.contains($0.id) }
        }
        if merged != sessions { sessions = merged }
    }
}
