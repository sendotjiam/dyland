import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct ProcessScannerTests {
    @Test func findsSpawnedProcessWithItsWorkingDirectory() async throws {
        let dir = try makeTempDir()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        process.currentDirectoryURL = dir
        try process.run()
        defer { process.terminate() }

        let entries = ProcessScanner.scan(names: ["sleep"])
        let mine = try #require(entries.first { $0.pid == process.processIdentifier })
        #expect(mine.name == "sleep")
        #expect(mine.cwd == dir.path)
        let started = try #require(mine.startedAt)
        #expect(abs(started.timeIntervalSinceNow) < 10)

        let provider = ProcessProvider(table: ["sleep": .other])
        let session = try #require(await provider.snapshot().first { $0.pid == process.processIdentifier })
        #expect(session.state == .live)
        #expect(session.cwd == dir.path)
    }

    @Test func livenessChecksPidAndStartTime() {
        let me = ProcessInfo.processInfo.processIdentifier
        #expect(ProcessScanner.isAlive(pid: me, sessionStartedAt: nil))
        #expect(ProcessScanner.isAlive(pid: me, sessionStartedAt: Date()))
        // A session file older than the process means the pid was reused.
        #expect(!ProcessScanner.isAlive(pid: me, sessionStartedAt: Date(timeIntervalSince1970: 1_000_000)))
        #expect(!ProcessScanner.isAlive(pid: 999_999, sessionStartedAt: nil))
    }

    @Test func lineageWalksUpToTheParent() {
        let me = ProcessInfo.processInfo.processIdentifier
        let chain = ProcessScanner.lineage(of: me)
        #expect(chain.first == me)
        #expect(chain.dropFirst().first == getppid())
        #expect(!chain.contains(1))
        #expect(ProcessScanner.lineage(of: 999_999).isEmpty)
    }

    @Test func namesScriptsRunByAnInterpreter() {
        #expect(ProcessScanner.identity(executable: "/usr/local/bin/aider", arguments: []) == "aider")
        #expect(ProcessScanner.identity(executable: "/opt/homebrew/bin/node",
                                        arguments: ["node", "--no-warnings", "/opt/homebrew/bin/gemini", "chat"]) == "gemini")
        #expect(ProcessScanner.identity(executable: "/usr/bin/python3.12",
                                        arguments: ["python3.12", "/Users/dev/.venv/bin/aider.py"]) == "aider")
        // Only the script counts, not a later argument, and only for interpreters.
        #expect(ProcessScanner.identity(executable: "/opt/homebrew/bin/node",
                                        arguments: ["node", "server.js", "gemini"]) == "server")
        #expect(ProcessScanner.identity(executable: "/bin/zsh", arguments: ["zsh", "gemini"]) == "zsh")
        #expect(ProcessScanner.identity(executable: "/opt/homebrew/bin/node", arguments: ["node"]) == "node")
    }

    @Test func processesStartedAfterAScanAreFound() throws {
        _ = ProcessScanner.scan(names: ["sleep"])   // fills the cache
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        try process.run()
        #expect(ProcessScanner.scan(names: ["sleep"]).contains { $0.pid == process.processIdentifier })
        process.terminate()
        process.waitUntilExit()
        #expect(!ProcessScanner.scan(names: ["sleep"]).contains { $0.pid == process.processIdentifier })
    }
}
