import Foundation

public struct GitInfo: Sendable, Equatable {
    /// Top level of the working tree that contains the directory.
    public var root: String
    /// Name of the repository, which for a linked worktree is the main checkout's folder name.
    public var repoName: String
    /// Nil when HEAD is detached.
    public var branch: String?
    public var isLinkedWorktree: Bool

    public init(root: String, repoName: String, branch: String?, isLinkedWorktree: Bool) {
        self.root = root
        self.repoName = repoName
        self.branch = branch
        self.isLinkedWorktree = isLinkedWorktree
    }
}

/// Resolves a directory to its repository and branch with `git`, once per directory.
public actor GitResolver {
    private var cache: [String: GitInfo?] = [:]

    public init() {}

    public func info(for directory: String) async -> GitInfo? {
        if let cached = cache[directory] { return cached }
        let info = await Self.resolve(directory)
        cache[directory] = .some(info)
        return info
    }

    /// Forget every answer, so branch changes are picked up on the next lookup.
    public func invalidate() {
        cache.removeAll()
    }

    private static func resolve(_ directory: String) async -> GitInfo? {
        let git = "/usr/bin/git"
        guard let paths = await Shell.run(git, ["-C", directory, "rev-parse", "--path-format=absolute",
                                                "--show-toplevel", "--git-common-dir", "--git-dir"]) else { return nil }
        let lines = paths.split(separator: "\n").map(String.init)
        guard lines.count == 3 else { return nil }
        // `branch --show-current` also works before the first commit and prints nothing when detached.
        let branch = await Shell.run(git, ["-C", directory, "branch", "--show-current"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let commonDir = URL(fileURLWithPath: lines[1])
        // The common dir is "<main checkout>/.git"; a bare repository is its own name.
        let repoURL = commonDir.lastPathComponent == ".git" ? commonDir.deletingLastPathComponent() : commonDir
        return GitInfo(root: lines[0], repoName: repoURL.lastPathComponent,
                       branch: branch?.isEmpty == false ? branch : nil,
                       isLinkedWorktree: lines[1] != lines[2])
    }
}
