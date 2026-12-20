import DiffModel
import Foundation

extension GitService: ChangeTracking {
    public func checkpoint(_ repository: Repository) async throws(GitError) -> Checkpoint {
        Checkpoint(repository: repository, tree: try await workingTreeObject(in: repository))
    }

    public func change(since checkpoint: Checkpoint) async throws(GitError) -> WorkingTreeChange {
        let repository = checkpoint.repository
        let tree = try await workingTreeObject(in: repository)
        guard tree != checkpoint.tree else {
            return WorkingTreeChange(checkpoint: checkpoint, tree: tree, files: [], paths: [], canCommitAlone: false)
        }
        let display = try await git(
            Self.diffOptions + ["--find-renames", "--end-of-options", checkpoint.tree, tree], in: repository)
        let patch = try await git(
            Self.diffOptions + ["--binary", "--full-index", "--no-renames", "--end-of-options", checkpoint.tree, tree],
            in: repository)
        let names = try await git(
            ["diff", "--name-status", "--no-renames", "-z", "--end-of-options", checkpoint.tree, tree],
            in: repository)
        let paths = Self.paths(fromNameStatus: names.stdout)
        let head = try await headCommit(in: repository)
        let applies = try await withTemporaryIndex(in: repository) { index async throws(GitError) -> Bool in
            try await readTree(head, into: index, in: repository)
            let check = try await git(
                ["apply", "--cached", "--check", "--binary"], in: repository, successCodes: [0, 1],
                input: patch.stdout, environment: index)
            return check.status == 0
        }
        return WorkingTreeChange(
            checkpoint: checkpoint, tree: tree, files: parser.parse(display.stdout).sorted { $0.path < $1.path },
            paths: paths, canCommitAlone: applies, patch: patch.stdout)
    }

    public func commit(_ change: WorkingTreeChange, message: String) async throws(GitError) -> String {
        let repository = change.checkpoint.repository
        guard !change.isEmpty else { throw .nothingToCommit }
        let head = try await headCommit(in: repository)
        // Build the commit's tree from HEAD plus the change alone, in an index of its own, so the
        // user's index and other uncommitted work are left as they are.
        let tree = try await withTemporaryIndex(in: repository) { index async throws(GitError) -> String in
            try await readTree(head, into: index, in: repository)
            let applied = try await git(
                ["apply", "--cached", "--binary"], in: repository, successCodes: [0, 1], input: change.patch,
                environment: index)
            guard applied.status == 0 else { throw .changeBuildsOnUncommittedWork }
            return try await git(["write-tree"], in: repository, environment: index).trimmedText
        }
        var arguments = ["commit-tree", tree]
        if let head { arguments += ["-p", head] }
        let commit = try await git(
            arguments + ["-F", "-"], in: repository, input: Data(Self.commitMessage(message).utf8)
        ).trimmedText
        let subject = Self.commitMessage(message).prefix { $0 != "\n" }
        // Moves the checked-out branch, or HEAD itself when detached, only if nobody committed meanwhile.
        _ = try await git(
            ["update-ref", "-m", "commit: \(subject)", "HEAD", commit, head ?? ""], in: repository)
        try await stage(change, committedAs: commit, in: repository)
        return try await git(["rev-parse", "--short", commit], in: repository).trimmedText
    }

    public func revert(_ change: WorkingTreeChange) async throws(GitError) {
        let repository = change.checkpoint.repository
        let restored = change.paths.filter { $0.status != .added }.map(\.path)
        if !restored.isEmpty {
            _ = try await git(
                [
                    "restore", "--source=\(change.checkpoint.tree)", "--worktree", "--pathspec-from-file=-",
                    "--pathspec-file-nul",
                ], in: repository, input: Self.nulSeparated(restored), environment: Self.literalPathspecs)
        }
        for path in change.paths where path.status == .added {
            try Self.removeAddedFile(path.path, in: repository.rootURL)
        }
    }

    // MARK: Helpers

    /// Plain unified diff output, whatever the user's config says.
    static let diffOptions = [
        "diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--submodule=short",
        "--src-prefix=a/", "--dst-prefix=b/",
    ]

    /// Treats paths as names, never as glob patterns.
    static let literalPathspecs = ["GIT_LITERAL_PATHSPECS": "1"]

    /// A tree object of the working tree as `git add --all` would see it.
    private func workingTreeObject(in repository: Repository) async throws(GitError) -> String {
        try await withTemporaryIndex(in: repository, copyingRealIndex: true) {
            index async throws(GitError) -> String in
            _ = try await git(["add", "--all", "--", "."], in: repository, environment: index)
            return try await git(["write-tree"], in: repository, environment: index).trimmedText
        }
    }

    /// The commit `HEAD` points at, or `nil` before the first commit.
    private func headCommit(in repository: Repository) async throws(GitError) -> String? {
        let head = try await git(
            ["rev-parse", "--verify", "-q", "HEAD^{commit}"], in: repository, successCodes: [0, 1])
        return head.status == 0 ? head.trimmedText : nil
    }

    private func readTree(
        _ commit: String?, into index: [String: String], in repository: Repository
    ) async throws(GitError) {
        _ = try await git(["read-tree"] + (commit.map { [$0] } ?? ["--empty"]), in: repository, environment: index)
    }

    /// Runs `body` with an index file of its own, passed as the environment that points git at it.
    ///
    /// Copying the real index first lets `git add` skip files whose timestamps haven't changed, so
    /// recording a large working tree reads only what changed.
    private func withTemporaryIndex<Value>(
        in repository: Repository, copyingRealIndex: Bool = false,
        _ body: ([String: String]) async throws(GitError) -> Value
    ) async throws(GitError) -> Value {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "loupe-index-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .launchFailed(reason: error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: folder) }
        let index = folder.appending(path: "index")
        if copyingRealIndex {
            let path = try await git(["rev-parse", "--git-path", "index"], in: repository).trimmedText
            let real = URL(fileURLWithPath: path, relativeTo: repository.rootURL)
            // A repository with nothing staged yet may have no index; git starts an empty one.
            try? FileManager.default.copyItem(at: real, to: index)
        }
        return try await body(["GIT_INDEX_FILE": index.path])
    }

    /// Brings the user's index up to the new commit for the paths the change touched.
    ///
    /// Staged work in other files stays staged. Where the user had staged something in a file the
    /// agent changed too and the change can't be added on top, that file's entry is reset to the new
    /// commit; its content is still in the working tree, so nothing is lost.
    private func stage(
        _ change: WorkingTreeChange, committedAs commit: String, in repository: Repository
    )
        async throws(GitError)
    {
        let applied = try await git(
            ["apply", "--cached", "--binary"], in: repository, successCodes: [0, 1], input: change.patch)
        guard applied.status != 0 else { return }
        _ = try await git(
            ["reset", "-q", commit, "--pathspec-from-file=-", "--pathspec-file-nul"], in: repository,
            input: Self.nulSeparated(change.paths.map(\.path)), environment: Self.literalPathspecs)
    }

    /// Deletes a file the agent created, and any folders it made that are now empty.
    private static func removeAddedFile(_ path: String, in root: URL) throws(GitError) {
        let fileManager = FileManager.default
        var url = root.appending(path: path, directoryHint: .notDirectory)
        do {
            try fileManager.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Already gone.
        } catch {
            throw .couldNotRestore(path: path, reason: error.localizedDescription)
        }
        let rootPath = root.standardizedFileURL.path
        url = url.deletingLastPathComponent()
        while url.standardizedFileURL.path.count > rootPath.count,
            (try? fileManager.contentsOfDirectory(atPath: url.path))?.isEmpty == true
        {
            try? fileManager.removeItem(at: url)
            url = url.deletingLastPathComponent()
        }
    }

    /// A message with surrounding blank space trimmed and a final newline, as git writes them.
    static func commitMessage(_ message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.isEmpty ? "Change code from review" : trimmed) + "\n"
    }

    static func paths(fromNameStatus data: Data) -> [WorkingTreeChange.Path] {
        let fields = data.split(separator: 0, omittingEmptySubsequences: false).map { String(lossyUTF8: $0) }
        var paths: [WorkingTreeChange.Path] = []
        var index = 0
        while index + 1 < fields.count {
            let status: WorkingTreeChange.Path.Status =
                switch fields[index].first {
                case "A": .added
                case "D": .deleted
                default: .modified
                }
            paths.append(WorkingTreeChange.Path(status: status, path: fields[index + 1]))
            index += 2
        }
        return paths
    }

    private static func nulSeparated(_ paths: [String]) -> Data {
        Data(paths.joined(separator: "\0").utf8) + Data([0])
    }
}

extension GitRunner.Output {
    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
