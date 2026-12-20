import DiffModel
import Foundation
import GitKit
import Testing

@testable import DiffFeature

@MainActor
struct DiffScreenModelTests {
    @Test func openingSelectsTheFirstFile() async throws {
        let model = DiffScreenModel(git: FakeGitService())
        model.open(FakeGitService.root)
        await model.waitForLoad()

        #expect(model.repository?.name == "orbit")
        #expect(model.currentBranch == "feature")
        #expect(model.baseBranch == "main")
        #expect(model.snapshot?.files.map(\.path) == ["a.txt", "b.txt"])
        #expect(model.selectedFileID == "a.txt")
        #expect(model.document?.file.id == "a.txt")
        #expect(model.subtitle == "Working tree on feature")
    }

    @Test func branchModeComparesWithTheBase() async throws {
        let git = FakeGitService()
        let model = DiffScreenModel(git: git)
        model.open(FakeGitService.root)
        await model.waitForLoad()

        model.select(mode: .branch)
        await model.waitForLoad()

        #expect(await git.requestedSources.last == .branch(head: "HEAD", base: "main"))
        #expect(model.subtitle == "feature into main")
        #expect(model.baseOptions == ["main"])
    }

    @Test func keepsTheSelectedFileAcrossRefreshes() async throws {
        let model = DiffScreenModel(git: FakeGitService())
        model.open(FakeGitService.root)
        await model.waitForLoad()

        model.select(fileID: "b.txt")
        let before = try #require(model.document)
        model.refresh()
        await model.waitForLoad()

        #expect(model.selectedFileID == "b.txt")
        // The file didn't change, so its prepared document is reused rather than rebuilt.
        #expect(model.document?.id == before.id)
    }

    @Test func viewedFilesStayViewedUntilTheirDiffChanges() async throws {
        let git = FakeGitService()
        let model = DiffScreenModel(git: git)
        model.open(FakeGitService.root)
        await model.waitForLoad()

        model.setViewed(true, fileID: "a.txt")
        model.setViewed(true, fileID: "b.txt")
        #expect(model.viewedCount == 2)

        await git.setContents("changed\n", for: "b.txt")
        model.refresh()
        await model.waitForLoad()

        #expect(model.viewedFileIDs == ["a.txt"])
    }

    @Test func filtersAndGroupsFiles() async throws {
        let model = DiffScreenModel(git: FakeGitService(paths: ["Sources/b.swift", "README.md", "Sources/a.swift"]))
        model.open(FakeGitService.root)
        await model.waitForLoad()

        #expect(model.fileGroups.map(\.directory) == ["", "Sources"])
        model.filterText = "srca"
        #expect(model.filteredFiles.map(\.path) == ["Sources/a.swift"])
    }

    @Test(arguments: [
        (0, 0, 0, 0),
        (2, 1, 2, 1),
        (100, 0, 5, 0),
        (1, 99, 1, 4),
        (60, 40, 3, 2),
    ])
    func changeBarSplitsFiveBlocks(additions: Int, deletions: Int, added: Int, removed: Int) {
        let blocks = ChangeBar.blocks(additions: additions, deletions: deletions)
        #expect(blocks.added == added)
        #expect(blocks.removed == removed)
    }

    @Test func showsGitErrors() async throws {
        let model = DiffScreenModel(git: FakeGitService(failure: .notARepository(path: "/tmp/elsewhere")))
        model.open(URL(fileURLWithPath: "/tmp/elsewhere"))
        await model.waitForLoad()

        #expect(model.repository == nil)
        #expect(model.errorMessage == GitError.notARepository(path: "/tmp/elsewhere").localizedDescription)
        #expect(!model.isLoading)
    }
}

private actor FakeGitService: GitServicing {
    static let root = URL(fileURLWithPath: "/tmp/orbit")

    private let failure: GitError?
    private var contents: [String: String]
    private(set) var requestedSources: [DiffSource] = []

    init(failure: GitError? = nil, paths: [String] = ["a.txt", "b.txt"]) {
        self.failure = failure
        contents = Dictionary(uniqueKeysWithValues: paths.map { ($0, "hello\n") })
    }

    func setContents(_ text: String, for path: String) {
        contents[path] = text
    }

    func openRepository(at url: URL) async throws(GitError) -> Repository {
        if let failure { throw failure }
        return Repository(rootURL: url)
    }

    func currentBranch(in _: Repository) async throws(GitError) -> String? { "feature" }
    func branches(in _: Repository) async throws(GitError) -> [String] { ["feature", "main"] }
    func defaultBaseBranch(in _: Repository, for _: String?) async throws(GitError) -> String? { "main" }

    func snapshot(of source: DiffSource, in _: Repository) async throws(GitError) -> DiffSnapshot {
        requestedSources.append(source)
        let files = contents.keys.sorted().map { path in
            FileDiff.untracked(path: path, data: Data((contents[path] ?? "").utf8))
        }
        return DiffSnapshot(source: source, files: files)
    }
}
