import Darwin
import Foundation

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

    /// Processes whose executable, or interpreter script, is named in `names`.
    /// A match whose parent matched the same name is a helper and is left out.
    public static func scan(names: Set<String>) -> [ProcessEntry] {
        var found: [ProcessEntry] = []
        for pid in allPIDs() {
            guard let path = executablePath(pid) else { continue }
            let base = (path as NSString).lastPathComponent
            let isInterpreter = interpreters.contains(base) || base.hasPrefix("python")
            guard names.contains(base) || isInterpreter else { continue }
            guard let name = match(executable: path, arguments: isInterpreter ? arguments(pid) : [], names: names),
                  let info = bsdInfo(pid) else { continue }
            found.append(ProcessEntry(
                pid: pid, parentPID: Int32(info.pbi_ppid), name: name, cwd: workingDirectory(pid),
                startedAt: Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6)))
        }
        let byPID = Dictionary(uniqueKeysWithValues: found.map { ($0.pid, $0.name) })
        return found.filter { byPID[$0.parentPID] != $0.name }
    }

    /// The table name a process matches, or nil.
    static func match(executable: String, arguments: [String], names: Set<String>) -> String? {
        let base = (executable as NSString).lastPathComponent
        if names.contains(base) { return base }
        guard interpreters.contains(base) || base.hasPrefix("python") else { return nil }
        // The script is the first argument after argv[0] that is not a flag.
        guard let script = arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) else { return nil }
        let name = ((script as NSString).lastPathComponent as NSString).deletingPathExtension
        return names.contains(name) ? name : nil
    }

    /// True if `pid` exists and, when the session's start time is known, the process
    /// is not younger than the session (which would mean the pid was reused).
    public static func isAlive(pid: Int32, sessionStartedAt: Date?) -> Bool {
        guard let info = bsdInfo(pid) else { return false }
        guard let sessionStartedAt else { return true }
        return Double(info.pbi_start_tvsec) <= sessionStartedAt.timeIntervalSince1970 + 10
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
