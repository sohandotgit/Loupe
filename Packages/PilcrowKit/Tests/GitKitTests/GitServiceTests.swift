import DiffModel
import Foundation
import Testing

@testable import GitKit

/// Runs the real `git` against throwaway repositories in a temporary folder.
struct GitServiceTests {
    private let service = GitService()

    @Test func workingTreeIncludesStagedUnstagedAndUntracked() async throws {
        let repo = try TemporaryRepository()
        try repo.write("staged.txt", "one\n")
        try repo.write("unstaged.txt", "one\n")
        try repo.git("add", ".")
        try repo.git("commit", "-q", "-m", "Initial")
        try repo.write("staged.txt", "two\n")
        try repo.git("add", "staged.txt")
        try repo.write("unstaged.txt", "two\n")
        try repo.write("new folder/untracked.txt", "fresh\n")

        let repository = try await service.openRepository(at: repo.url)
        let snapshot = try await service.snapshot(of: .workingTree, in: repository)

        #expect(snapshot.files.map(\.path) == ["new folder/untracked.txt", "staged.txt", "unstaged.txt"])
        #expect(snapshot.files[0].change == .untracked)
        #expect(snapshot.files[1].lines.map(\.text) == ["one", "two"])
    }

    @Test func worksBeforeTheFirstCommit() async throws {
        let repo = try TemporaryRepository()
        try repo.write("a.txt", "a\n")
        try repo.git("add", "a.txt")
        try repo.write("b.txt", "b\n")

        let repository = try await service.openRepository(at: repo.url)
        let snapshot = try await service.snapshot(of: .workingTree, in: repository)
        #expect(snapshot.files.map(\.change) == [.added, .untracked])
    }

    @Test func branchDiffUsesMergeBase() async throws {
        let repo = try TemporaryRepository()
        try repo.write("shared.txt", "base\n")
        try repo.git("add", ".")
        try repo.git("commit", "-q", "-m", "Base")
        try repo.git("branch", "-M", "main")
        try repo.git("checkout", "-q", "-b", "feature")
        try repo.write("feature.txt", "feature\n")
        try repo.git("add", ".")
        try repo.git("commit", "-q", "-m", "Feature")
        try repo.git("checkout", "-q", "main")
        try repo.write("main-only.txt", "main\n")
        try repo.git("add", ".")
        try repo.git("commit", "-q", "-m", "Main moves on")
        try repo.git("checkout", "-q", "feature")

        let repository = try await service.openRepository(at: repo.url)
        #expect(try await service.currentBranch(in: repository) == "feature")
        #expect(try await service.branches(in: repository) == ["feature", "main"])
        #expect(try await service.defaultBaseBranch(in: repository, for: "feature") == "main")

        let snapshot = try await service.snapshot(of: .branch(head: "HEAD", base: "main"), in: repository)
        #expect(snapshot.files.map(\.path) == ["feature.txt"])
        #expect(snapshot.commitCount == 1)
        #expect(snapshot.commits.map(\.subject) == ["Feature"])
    }

    @Test func rejectsFoldersOutsideARepository() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "pilcrow-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        await #expect(throws: GitError.notARepository(path: folder.path)) {
            try await service.openRepository(at: folder)
        }
    }
}
