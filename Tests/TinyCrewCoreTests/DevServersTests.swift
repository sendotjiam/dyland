import Darwin
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct DevServersTests {
    func socket(_ port: Int, cwd: String? = "/Users/me/code/app", pid: Int32 = 1) -> ListeningSocket {
        ListeningSocket(port: port, pid: pid, cwd: cwd)
    }

    @Test func keepsProjectServersAndDropsTheRest() {
        let ports = DevServers.ports(from: [
            socket(5173), socket(3000),
            socket(3000, pid: 2),                 // the same port on IPv4 and IPv6
            socket(5000, cwd: "/"),               // a system service, started by launchd
            socket(6768, cwd: nil),               // folder unknown
            socket(61474),                        // an ephemeral port: a helper, not a server
            socket(80),                           // privileged
        ])
        #expect(ports == [3000, 5173])
    }

    @Test func showsThreeAndCountsTheRest() {
        #expect(DevServers.chips([3000]) == DevServers.Chips(shown: [3000], more: 0))
        #expect(DevServers.chips([3000, 4000, 5000]) == DevServers.Chips(shown: [3000, 4000, 5000], more: 0))
        #expect(DevServers.chips([1, 2, 3, 4, 5]) == DevServers.Chips(shown: [1, 2, 3], more: 2))
    }

    @Test func scanFindsASocketThisProcessListensOn() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        try #require(bound == 0)
        try #require(listen(fd, 1) == 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        let port = Int(UInt16(bigEndian: address.sin_port))

        let me = ProcessInfo.processInfo.processIdentifier
        let mine = try #require(DevServers.scan().first { $0.pid == me && $0.port == port })
        #expect(mine.cwd == FileManager.default.currentDirectoryPath)
    }
}
