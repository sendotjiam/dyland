import Foundation
import Testing
@testable import DylandCore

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

    @Test func matchesScriptsRunByAnInterpreter() {
        #expect(ProcessScanner.match(executable: "/usr/local/bin/aider", arguments: [], names: ["aider"]) == "aider")
        #expect(ProcessScanner.match(executable: "/opt/homebrew/bin/node",
                                     arguments: ["node", "--no-warnings", "/opt/homebrew/bin/gemini", "chat"],
                                     names: ["gemini"]) == "gemini")
        #expect(ProcessScanner.match(executable: "/usr/bin/python3.12",
                                     arguments: ["python3.12", "/Users/dev/.venv/bin/aider.py"],
                                     names: ["aider"]) == "aider")
        #expect(ProcessScanner.match(executable: "/opt/homebrew/bin/node",
                                     arguments: ["node", "server.js", "gemini"], names: ["gemini"]) == nil)
        #expect(ProcessScanner.match(executable: "/bin/zsh", arguments: ["zsh", "gemini"], names: ["gemini"]) == nil)
    }
}
