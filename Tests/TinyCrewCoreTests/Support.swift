import Foundation
@testable import TinyCrewCore

enum Fixtures {
    static let root = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!
    static func url(_ path: String) -> URL { root.appendingPathComponent(path) }
    static func text(_ path: String) -> String { try! String(contentsOf: url(path), encoding: .utf8) }
}

/// A fresh temporary directory, as the kernel names it (/private/var, not /var).
/// `URL.resolvingSymlinksInPath` strips "/private", so this goes through realpath(3).
func makeTempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tiny-crew-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    let resolved = realpath(url.path, nil)!
    defer { free(resolved) }
    return URL(fileURLWithPath: String(cString: resolved))
}

struct FakeProvider: SessionProvider {
    var sessions: [AgentSession]
    func snapshot() async -> [AgentSession] { sessions }
}
