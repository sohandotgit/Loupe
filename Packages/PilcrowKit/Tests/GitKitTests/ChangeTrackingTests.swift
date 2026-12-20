import DiffModel
import Foundation
import Testing

@testable import GitKit

/// Checkpoints, commits and reverts against the real `git`, in throwaway repositories.
@Suite(.serialized)
struct ChangeTrackingTests {
    private let service = GitService()

    /// A repository with one commit holding `a.txt` and `b.txt`.
    private func committedRepository() throws -> TemporaryRepository {
        let repo = try TemporaryRepository()
        try repo.write("a.txt", "one\ntwo\nthree\n")
        try repo.write("b.txt", "bee\n")
        try repo.git("add", ".")
        try repo.git("commit", "-q", "-m", "Initial")
        return repo
    }

    @Test func checkpointLeavesTheRepositoryAlone() async throws {
        let repo = try committedRepository()
        try repo.write("a.txt", "one\nTWO\nthree\n")
        try repo.git("add", "a.txt")
        try repo.write("new.txt", "fresh\n")
        let statusBefore = try repo.output("status", "--porcelain")
        let headBefore = try repo.output("rev-parse", "HEAD")

        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        #expect(try repo.output("status", "--porcelain") == statusBefore)
        #expect(try repo.output("rev-parse", "HEAD") == headBefore)
        #expect(try repo.output("stash", "list").isEmpty)
        #expect(try repo.output("cat-file", "-t", checkpoint.tree) == "tree")
        let unchanged = try await service.change(since: checkpoint)
        #expect(unchanged.isEmpty)
    }

    @Test func changeListsWhatTheAgentDid() async throws {
        let repo = try committedRepository()
        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        try repo.write("a.txt", "one\n2\nthree\n")
        try FileManager.default.removeItem(at: repo.url.appending(path: "b.txt"))
        try repo.write("Sources/New.swift", "let x = 1\n")

        let change = try await service.change(since: checkpoint)
        #expect(
            change.paths
                == [
                    .init(status: .modified, path: "a.txt"), .init(status: .added, path: "Sources/New.swift"),
                    .init(status: .deleted, path: "b.txt"),
                ].sorted { $0.path < $1.path })
        #expect(change.files.map(\.path) == ["Sources/New.swift", "a.txt", "b.txt"])
        #expect(change.additions == 2)
        #expect(change.deletions == 2)
        #expect(change.canCommitAlone)
    }

    @Test func commitTakesOnlyTheAgentsChange() async throws {
        let repo = try committedRepository()
        // The user's own work: a staged edit and an unstaged one, in other files.
        try repo.write("staged.txt", "mine\n")
        try repo.git("add", "staged.txt")
        try repo.write("b.txt", "bee\nmy unstaged line\n")
        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        try repo.write("a.txt", "one\n2\nthree\n")
        try repo.write("added.txt", "agent\n")
        let change = try await service.change(since: checkpoint)
        let hash = try await service.commit(change, message: "  Spell out two as a digit\n\n")

        #expect(try repo.output("rev-parse", "--short", "HEAD") == hash)
        #expect(try repo.output("log", "-1", "--format=%B") == "Spell out two as a digit")
        #expect(try repo.output("log", "-1", "--format=%an <%ae>") == "Test <test@example.com>")
        #expect(try repo.output("show", "--name-only", "--format=", "HEAD") == "a.txt\nadded.txt")
        #expect(try repo.output("rev-list", "--count", "HEAD") == "2")
        // The user's work is as it was: still staged, still unstaged, and the agent's files are clean.
        #expect(try repo.output("diff", "--cached", "--name-only") == "staged.txt")
        #expect(try repo.output("diff", "--name-only") == "b.txt")
        #expect(try repo.read("b.txt") == "bee\nmy unstaged line\n")
        #expect(try repo.output("reflog", "-1", "--format=%gs") == "commit: Spell out two as a digit")
    }

    @Test func aChangeToUncommittedLinesCannotBeCommittedAlone() async throws {
        let repo = try committedRepository()
        try repo.write("a.txt", "one\ntwo\nthree\nfour, not committed\n")
        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        try repo.write("a.txt", "one\ntwo\nthree\nfour, by the agent\n")
        let change = try await service.change(since: checkpoint)
        #expect(!change.canCommitAlone)
        await #expect(throws: GitError.changeBuildsOnUncommittedWork) {
            try await service.commit(change, message: "Edit four")
        }
        #expect(try repo.output("rev-list", "--count", "HEAD") == "1")
    }

    @Test func revertPutsEveryFileBack() async throws {
        let repo = try committedRepository()
        try repo.write("b.txt", "bee\nmine\n")
        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        try repo.write("a.txt", "changed\n")
        try repo.write("b.txt", "bee\nmine\nagent\n")
        try FileManager.default.removeItem(at: repo.url.appending(path: "a.txt"))
        try repo.write("deep/er/new [1].txt", "new\n")
        let change = try await service.change(since: checkpoint)
        try await service.revert(change)

        #expect(try repo.read("a.txt") == "one\ntwo\nthree\n")
        #expect(try repo.read("b.txt") == "bee\nmine\n")
        #expect(!repo.exists("deep"))
        #expect(try await service.change(since: checkpoint).isEmpty)
    }

    @Test func commitsBeforeTheFirstCommit() async throws {
        let repo = try TemporaryRepository()
        try repo.write("mine.txt", "mine\n")
        let repository = try await service.openRepository(at: repo.url)
        let checkpoint = try await service.checkpoint(repository)

        try repo.write("agent.txt", "agent\n")
        let change = try await service.change(since: checkpoint)
        #expect(change.canCommitAlone)
        _ = try await service.commit(change, message: "Add agent file")
        #expect(try repo.output("show", "--name-only", "--format=", "HEAD") == "agent.txt")
        #expect(try repo.output("status", "--porcelain") == "?? mine.txt")
    }
}
