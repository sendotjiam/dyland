import Darwin
import Foundation

/// A TCP socket some process is listening on.
public struct ListeningSocket: Sendable, Equatable {
    public var port: Int
    public var pid: Int32
    /// The listening process's working directory, nil if it could not be read.
    public var cwd: String?

    public init(port: Int, pid: Int32, cwd: String?) {
        self.port = port
        self.pid = pid
        self.cwd = cwd
    }
}

/// Finds local development servers: the things left listening on a port after a
/// `npm run dev` that nobody stopped.
public enum DevServers {
    /// Ports that look like a project's server, lowest first.
    ///
    /// Two rules cut the noise, which on a working Mac is most of the list:
    /// - the port is a registered one (1024 to 49151). Helpers and agents talk to
    ///   themselves on ephemeral ports;
    /// - the process was started in a folder. Apps and system services are started by
    ///   launchd in "/".
    public static func ports(from sockets: [ListeningSocket]) -> [Int] {
        Set(sockets.filter { registered.contains($0.port) && $0.cwd != nil && $0.cwd != "/" }.map(\.port)).sorted()
    }

    static let registered = 1024..<49152

    public struct Chips: Equatable, Sendable {
        public var shown: [Int]
        /// How many more there are than are shown.
        public var more: Int
    }

    /// The ports to draw, and how many are left over.
    public static func chips(_ ports: [Int], limit: Int = 3) -> Chips {
        Chips(shown: Array(ports.prefix(limit)), more: max(0, ports.count - limit))
    }

    /// Every TCP socket in the listening state that belongs to a process of this user,
    /// read in-process through libproc. No subprocess is spawned.
    public static func scan() -> [ListeningSocket] {
        var found: [ListeningSocket] = []
        let stride = MemoryLayout<proc_fdinfo>.stride
        for pid in ProcessScanner.allPIDs() {
            // Fails for other users' processes, which are not ours to list.
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard size > 0 else { continue }
            var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride)
            let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &descriptors, size)
            var cwd: String??
            for descriptor in descriptors.prefix(Int(max(filled, 0)) / stride)
            where descriptor.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                var info = socket_fdinfo()
                let wanted = Int32(MemoryLayout<socket_fdinfo>.size)
                guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &info, wanted) == wanted,
                      info.psi.soi_kind == SOCKINFO_TCP,
                      info.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN else { continue }
                // The port sits in the low 16 bits, in network byte order.
                let raw = UInt16(truncatingIfNeeded: info.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport)
                if cwd == nil { cwd = .some(ProcessScanner.workingDirectory(pid)) }
                found.append(ListeningSocket(port: Int(UInt16(bigEndian: raw)), pid: pid, cwd: cwd ?? nil))
            }
        }
        return found
    }
}
