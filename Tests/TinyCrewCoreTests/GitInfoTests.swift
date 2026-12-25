import Foundation
import Testing
@testable import TinyCrewCore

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

    @Test func parsesStatusOutput() {
        let clean = GitStatus.parse("# branch.oid abc\n# branch.head main\n# branch.upstream origin/main\n# branch.ab +0 -0\n")
        #expect(clean == GitStatus(branch: "main", changed: 0, ahead: 0))

        let busy = GitStatus.parse("""
            # branch.oid abc
            # branch.head feat/rail-data
            # branch.upstream origin/feat/rail-data
            # branch.ab +2 -1
            1 .M N... 100644 100644 100644 aaa bbb Sources/a.swift
            2 R. N... 100644 100644 100644 aaa bbb R100 new.swift\told.swift
            u UU N... 100644 100644 100644 100644 aaa bbb ccc conflict.swift
            ? notes.txt
            ! build/
            """)
        #expect(busy == GitStatus(branch: "feat/rail-data", changed: 4, ahead: 2))

        // No upstream: nothing to be ahead of.
        #expect(GitStatus.parse("# branch.oid (initial)\n# branch.head main\n? a\n")
                == GitStatus(branch: "main", changed: 1, ahead: nil))
        #expect(GitStatus.parse("# branch.oid abc\n# branch.head (detached)\n").branch == nil)
        #expect(GitStatus.parse("") == GitStatus(branch: nil, changed: 0, ahead: nil))
    }

    @Test func countsChangedAndAheadWithoutTouchingTheIndex() async throws {
        let base = try makeTempDir()
        let origin = base.appendingPathComponent("origin.git")
        let repo = base.appendingPathComponent("alpha")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try await git(base, "init", "-q", "--bare", "-b", "main", origin.path)
        try await git(repo, "init", "-q", "-b", "main")
        try "one".write(to: repo.appendingPathComponent("tracked.txt"), atomically: true, encoding: .utf8)
        try await git(repo, "add", ".")
        try await git(repo, "commit", "-q", "-m", "init")
        try await git(repo, "remote", "add", "origin", origin.path)
        try await git(repo, "push", "-q", "-u", "origin", "main")

        let resolver = GitResolver()
        var info = try #require(await resolver.info(for: repo.path))
        #expect(info.changed == 0)
        #expect(info.ahead == 0)

        try await git(repo, "commit", "-q", "--allow-empty", "-m", "local")
        try "two".write(to: repo.appendingPathComponent("tracked.txt"), atomically: true, encoding: .utf8)
        try "new".write(to: repo.appendingPathComponent("untracked.txt"), atomically: true, encoding: .utf8)
        // A plain `git status` would refresh the index here and rewrite it.
        let index = repo.appendingPathComponent(".git/index").path
        let before = try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date
        try await Task.sleep(for: .milliseconds(1100))

        info = try #require(await resolver.info(for: repo.path, maxAge: 0))
        #expect(info.changed == 2)
        #expect(info.ahead == 1)
        let after = try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date
        #expect(before == after)
    }

    @Test func answersAreReusedUntilTheyAreTooOld() async throws {
        let repo = try makeTempDir()
        try await git(repo, "init", "-q", "-b", "main")
        let resolver = GitResolver()
        #expect(await resolver.info(for: repo.path)?.changed == 0)
        try "x".write(to: repo.appendingPathComponent("x"), atomically: true, encoding: .utf8)
        #expect(await resolver.info(for: repo.path)?.changed == 0)
        #expect(await resolver.info(for: repo.path, maxAge: 60)?.changed == 0)
        #expect(await resolver.info(for: repo.path, maxAge: 0)?.changed == 1)
    }
}
