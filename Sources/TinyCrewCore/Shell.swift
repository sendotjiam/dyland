import Foundation

public enum TinyCrewCore {
    public static let version = "0.3.0"
}

enum Shell {
    /// Runs a command and returns its standard output, or nil if it could not start,
    /// exited non-zero, or ran past `timeout` seconds.
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 2) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let output = Pipe()
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch {
                    continuation.resume(returning: nil)
                    return
                }
                let pid = process.processIdentifier
                let killer = DispatchWorkItem { kill(pid, SIGTERM) }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
                // Drain the pipe before waiting, or a large output blocks the child.
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                killer.cancel()
                let ok = process.terminationReason == .exit && process.terminationStatus == 0
                continuation.resume(returning: ok ? String(decoding: data, as: UTF8.self) : nil)
            }
        }
    }
}

extension String {
    /// Path with `.`, `..` and any trailing slash removed, for comparing directories.
    var standardizedPath: String { URL(fileURLWithPath: self).standardizedFileURL.path }
}
