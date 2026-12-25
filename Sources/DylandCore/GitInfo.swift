import Foundation

public struct GitInfo: Sendable, Equatable {
    /// Top level of the working tree that contains the directory.
    public var root: String
    /// Name of the repository, which for a linked worktree is the main checkout's folder name.
    public var repoName: String
    /// Nil when HEAD is detached.
    public var branch: String?
    public var isLinkedWorktree: Bool
    /// Paths with uncommitted changes, untracked files included.
    public var changed: Int
    /// Commits not yet on the upstream branch. Nil when the branch has no upstream.
    public var ahead: Int?

    public init(root: String, repoName: String, branch: String?, isLinkedWorktree: Bool,
                changed: Int = 0, ahead: Int? = nil) {
        self.root = root
        self.repoName = repoName
        self.branch = branch
        self.isLinkedWorktree = isLinkedWorktree
        self.changed = changed
        self.ahead = ahead
    }
}

/// What `git status --porcelain=v2 --branch` says about a working tree.
public struct GitStatus: Sendable, Equatable {
    /// Nil when HEAD is detached.
    public var branch: String?
    public var changed: Int
    public var ahead: Int?

    public init(branch: String?, changed: Int, ahead: Int?) {
        self.branch = branch
        self.changed = changed
        self.ahead = ahead
    }

    public static func parse(_ output: String) -> GitStatus {
        var status = GitStatus(branch: nil, changed: 0, ahead: nil)
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: " ")
            switch fields.first {
            case "#":
                guard fields.count >= 3 else { continue }
                if fields[1] == "branch.head", fields[2] != "(detached)" {
                    // A branch name cannot hold a space, so the third field is all of it.
                    status.branch = String(fields[2])
                } else if fields[1] == "branch.ab" {
                    status.ahead = Int(fields[2].dropFirst())
                }
            // Changed, renamed, unmerged and untracked entries. "!" is an ignored file.
            case "1", "2", "u", "?":
                status.changed += 1
            default:
                continue
            }
        }
        return status
    }
}

/// Resolves a directory to its repository, branch and pending work with `git`.
public actor GitResolver {
    private var cache: [String: (answer: Task<GitInfo?, Never>, at: TimeInterval)] = [:]

    public init() {}

    /// An answer is reused until `invalidate`, or, when `maxAge` is given, until it is
    /// that many seconds old.
    public func info(for directory: String, maxAge: TimeInterval? = nil) async -> GitInfo? {
        let now = ProcessInfo.processInfo.systemUptime
        if let cached = cache[directory], maxAge.map({ now - cached.at < $0 }) ?? true {
            return await cached.answer.value
        }
        // The lookup is stored before it finishes, so callers that ask meanwhile share it.
        let answer = Task { await Self.resolve(directory) }
        cache[directory] = (answer, now)
        return await answer.value
    }

    /// Forget every answer, so changes are picked up on the next lookup.
    public func invalidate() {
        cache.removeAll()
    }

    private static func resolve(_ directory: String) async -> GitInfo? {
        let git = "/usr/bin/git"
        guard let paths = await Shell.run(git, ["-C", directory, "rev-parse", "--path-format=absolute",
                                                "--show-toplevel", "--git-common-dir", "--git-dir"]) else { return nil }
        let lines = paths.split(separator: "\n").map(String.init)
        guard lines.count == 3 else { return nil }
        // Without optional locks `status` does not refresh the index, so it cannot collide
        // with a git command an agent is running in the same working tree.
        var status = await Shell.run(git, ["--no-optional-locks", "-C", directory,
                                           "status", "--porcelain=v2", "--branch"]).map(GitStatus.parse)
        if status == nil {
            // `status` can run past the timeout in a very large repository. The branch is cheap.
            let branch = await Shell.run(git, ["-C", directory, "branch", "--show-current"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            status = GitStatus(branch: branch?.isEmpty == false ? branch : nil, changed: 0, ahead: nil)
        }
        let commonDir = URL(fileURLWithPath: lines[1])
        // The common dir is "<main checkout>/.git"; a bare repository is its own name.
        let repoURL = commonDir.lastPathComponent == ".git" ? commonDir.deletingLastPathComponent() : commonDir
        return GitInfo(root: lines[0], repoName: repoURL.lastPathComponent, branch: status?.branch,
                       isLinkedWorktree: lines[1] != lines[2],
                       changed: status?.changed ?? 0, ahead: status?.ahead)
    }
}
