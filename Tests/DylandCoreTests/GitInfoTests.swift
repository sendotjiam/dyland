import Foundation
import Testing
@testable import DylandCore

@Suite struct GitInfoTests {
    func git(_ dir: URL, _ args: String...) async throws {
        let out = await Shell.run("/usr/bin/git", ["-C", dir.path, "-c", "user.name=t", "-c", "user.email=t@t"] + args, timeout: 10)
        try #require(out != nil, "git \(args) failed")
    }

    @Test func resolvesMainRepoLinkedWorktreeAndNonRepo() async throws {
        let base = try makeTempDir()
        let repo = base.appendingPathComponent("alpha")
        let sub = repo.appendingPathComponent("Sources")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try await git(repo, "init", "-q", "-b", "main")

        let resolver = GitResolver()
        // Works before the first commit, and from a subdirectory.
        let unborn = try #require(await resolver.info(for: sub.path))
        #expect(unborn == GitInfo(root: repo.path, repoName: "alpha", branch: "main", isLinkedWorktree: false))

        try await git(repo, "commit", "-q", "--allow-empty", "-m", "init")
        let linked = base.appendingPathComponent("wt-rail")
        try await git(repo, "worktree", "add", "-q", linked.path, "-b", "feat/rail-data")
        let info = try #require(await resolver.info(for: linked.path))
        #expect(info == GitInfo(root: linked.path, repoName: "alpha", branch: "feat/rail-data", isLinkedWorktree: true))

        #expect(await resolver.info(for: base.path) == nil)
    }

    @Test func cachesUntilInvalidated() async throws {
        let repo = try makeTempDir()
        try await git(repo, "init", "-q", "-b", "main")
        let resolver = GitResolver()
        #expect(await resolver.info(for: repo.path)?.branch == "main")
        try await git(repo, "checkout", "-q", "-b", "other")
        #expect(await resolver.info(for: repo.path)?.branch == "main")
        await resolver.invalidate()
        #expect(await resolver.info(for: repo.path)?.branch == "other")
    }
}
