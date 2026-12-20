import DiffModel
import Foundation
import GitKit
import Synchronization

/// Records the working tree as a counter: each agent run "edits" the files, and the change is
/// whatever ``edited`` holds.
final class FakeChanges: ChangeTracking, LineEditing {
    private struct State {
        var checkpoints = 0
        var edited: [String] = []
        var canCommitAlone = true
        var commits: [(paths: [String], message: String)] = []
        var reverted: [[String]] = []
        var replacements: [(lines: EditableLines, text: String)] = []
        var replaceError: GitError?
    }

    private let state = Mutex(State())

    init(canCommitAlone: Bool = true) {
        state.withLock { $0.canCommitAlone = canCommitAlone }
    }

    /// Paths the "agent" has changed since the last checkpoint.
    var edited: [String] {
        get { state.withLock { $0.edited } }
        set { state.withLock { $0.edited = newValue } }
    }

    var checkpointCount: Int { state.withLock { $0.checkpoints } }
    var commitMessages: [String] { state.withLock { $0.commits.map(\.message) } }
    var committedPaths: [[String]] { state.withLock { $0.commits.map(\.paths) } }
    var reverted: [[String]] { state.withLock { $0.reverted } }
    var replacements: [(lines: EditableLines, text: String)] { state.withLock { $0.replacements } }

    /// Makes every hand edit fail with `error`.
    func failEdits(with error: GitError) {
        state.withLock { $0.replaceError = error }
    }

    func contents(of path: String, in _: Repository) async throws(GitError) -> String {
        "// \(path)\nlet totalCount = 1\nlet totalSum = 2\n"
    }

    func replace(_ lines: EditableLines, with text: String, in _: Repository) async throws(GitError) {
        let error = state.withLock { state -> GitError? in
            if let error = state.replaceError { return error }
            state.replacements.append((lines, text))
            return nil
        }
        if let error { throw error }
    }

    func checkpoint(_ repository: Repository) async throws(GitError) -> Checkpoint {
        let count = state.withLock { state in
            state.checkpoints += 1
            return state.checkpoints
        }
        return Checkpoint(repository: repository, tree: "tree\(count)")
    }

    func change(since checkpoint: Checkpoint) async throws(GitError) -> WorkingTreeChange {
        let (paths, canCommitAlone) = state.withLock { ($0.edited, $0.canCommitAlone) }
        let files = paths.map { path in
            UnifiedDiffParser().parse(
                "diff --git a/\(path) b/\(path)\n--- a/\(path)\n+++ b/\(path)\n@@ -1 +1 @@\n-old\n+new\n"
            ).first
        }.compactMap(\.self)
        return WorkingTreeChange(
            checkpoint: checkpoint, tree: "edited-\(paths.joined())", files: files,
            paths: paths.map { .init(status: .modified, path: $0) }, canCommitAlone: canCommitAlone)
    }

    func commit(_ change: WorkingTreeChange, message: String) async throws(GitError) -> String {
        guard change.canCommitAlone else { throw .changeBuildsOnUncommittedWork }
        state.withLock { state in
            state.commits.append((change.paths.map(\.path), message))
            state.edited = []
        }
        return "abc1234"
    }

    func revert(_ change: WorkingTreeChange) async throws(GitError) {
        state.withLock { state in
            state.reverted.append(change.paths.map(\.path))
            state.edited = []
        }
    }
}
