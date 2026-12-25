import Darwin
import Foundation
import os

/// A running process that matched a name table.
public struct ProcessEntry: Sendable, Equatable {
    public var pid: Int32
    public var parentPID: Int32
    /// The table name it matched, e.g. "codex".
    public var name: String
    public var cwd: String?
    public var startedAt: Date?
}

/// Reads the process table in-process through libproc. No subprocess is spawned.
public enum ProcessScanner {
    /// Interpreters whose script argument, not their own name, identifies the agent.
    static let interpreters: Set<String> = ["node", "bun", "deno", "python", "Python"]

    /// What each pid is, remembered between scans. Naming a process costs a system call
    /// and an allocation, and a Mac runs a couple of thousand processes, so only pids
    /// that are new since the last scan are looked up.
    private struct Cache {
        var identities: [Int32: String] = [:]
        var rebuiltAt: TimeInterval = 0
    }
    private static let cache = OSAllocatedUnfairLock(initialState: Cache())
    /// A process can replace its program without changing pid (a wrapper script that
    /// `exec`s the agent), so everything is looked up afresh this often.
    static let rebuildInterval: TimeInterval = 30

    /// Processes whose executable, or interpreter script, is named in `names`.
    /// A match whose parent matched the same name is a helper and is left out.
    public static func scan(names: Set<String>) -> [ProcessEntry] {
        let matches = identities().filter { names.contains($0.value) }
        let found = matches.compactMap { pid, name -> ProcessEntry? in
            guard let info = bsdInfo(pid) else { return nil }
            return ProcessEntry(
                pid: pid, parentPID: Int32(info.pbi_ppid), name: name, cwd: workingDirectory(pid),
                startedAt: Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6))
        }
        return found.filter { matches[$0.parentPID] != $0.name }
    }

    /// The identity of every running process.
    static func identities() -> [Int32: String] {
        let pids = allPIDs()
        let now = ProcessInfo.processInfo.systemUptime
        return cache.withLock { cache in
            if now - cache.rebuiltAt > rebuildInterval {
                cache.identities.removeAll(keepingCapacity: true)
                cache.rebuiltAt = now
            } else {
                let live = Set(pids)
                cache.identities = cache.identities.filter { live.contains($0.key) }
            }
            for pid in pids where cache.identities[pid] == nil {
                guard let path = executablePath(pid) else { continue }
                let base = (path as NSString).lastPathComponent
                let isInterpreter = interpreters.contains(base) || base.hasPrefix("python")
                cache.identities[pid] = identity(executable: path, arguments: isInterpreter ? arguments(pid) : [])
            }
            return cache.identities
        }
    }

    /// What a process is: its executable's name, or for an interpreter the name of the
    /// script it runs (`node /opt/homebrew/bin/gemini` is "gemini").
    static func identity(executable: String, arguments: [String]) -> String {
        let base = (executable as NSString).lastPathComponent
        guard interpreters.contains(base) || base.hasPrefix("python"),
              // The script is the first argument after argv[0] that is not a flag.
              let script = arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) else { return base }
        return ((script as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    /// True if `pid` exists and, when the session's start time is known, the process
    /// is not younger than the session (which would mean the pid was reused).
    public static func isAlive(pid: Int32, sessionStartedAt: Date?) -> Bool {
        guard let info = bsdInfo(pid) else { return false }
        guard let sessionStartedAt else { return true }
        return Double(info.pbi_start_tvsec) <= sessionStartedAt.timeIntervalSince1970 + 10
    }

    /// The process and its ancestors, nearest first, stopping before launchd.
    public static func lineage(of pid: Int32) -> [Int32] {
        var chain: [Int32] = []
        var current = pid
        // The depth limit guards against a cycle if pids are reused mid-walk.
        while current > 1, chain.count < 32, let info = bsdInfo(current) {
            chain.append(current)
            current = Int32(info.pbi_ppid)
        }
        return chain
    }

    /// True if any running executable's path contains `fragment`.
    public static func isRunning(pathContaining fragment: String) -> Bool {
        allPIDs().contains { executablePath($0)?.contains(fragment) == true }
    }

    static func allPIDs() -> [Int32] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return pids.prefix(Int(max(filled, 0))).filter { $0 > 0 }
    }

    static func executablePath(_ pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)).map(UInt8.init(bitPattern:)), as: UTF8.self) : nil
    }

    static func workingDirectory(_ pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        return path.isEmpty ? nil : path
    }

    static func bsdInfo(_ pid: Int32) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    /// argv of a process, from `KERN_PROCARGS2`: argc, the executable path, padding, then the arguments.
    static func arguments(_ pid: Int32) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return [] }
        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }   // executable path
        while index < size, buffer[index] == 0 { index += 1 }   // padding
        var result: [String] = []
        while index < size, result.count < Int(argc) {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            result.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return result
    }
}

/// Agents that leave no readable session data: presence and working directory only.
public struct ProcessProvider: SessionProvider {
    public static let defaultTable: [String: AgentKind] = [
        "gemini": .gemini, "opencode": .opencode, "aider": .aider, "cursor-agent": .cursorAgent,
    ]
    let table: [String: AgentKind]

    public init(table: [String: AgentKind] = ProcessProvider.defaultTable) {
        self.table = table
    }

    public func snapshot() async -> [AgentSession] {
        ProcessScanner.scan(names: Set(table.keys)).map {
            AgentSession(id: "proc:\($0.pid)", agent: table[$0.name] ?? .other, state: .live,
                         cwd: $0.cwd, pid: $0.pid, startedAt: $0.startedAt)
        }
    }
}
