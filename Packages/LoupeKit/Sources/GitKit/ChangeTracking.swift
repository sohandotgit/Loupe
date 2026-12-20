import DiffModel
import Foundation

/// Records the working tree before an agent edits it, so its change can be reviewed, committed on
/// its own, or undone.
///
/// Implemented by ``GitService``; tests use fakes.
public protocol ChangeTracking: Sendable {
    /// Records every file in the working tree that git would see, tracked or untracked.
    ///
    /// Nothing in the repository changes: no commit, branch, stash or index entry is made.
    func checkpoint(_ repository: Repository) async throws(GitError) -> Checkpoint

    /// What changed in the working tree since `checkpoint`.
    func change(since checkpoint: Checkpoint) async throws(GitError) -> WorkingTreeChange

    /// Commits `change`, and only it, on top of `HEAD` with the user's own Git identity.
    ///
    /// Other uncommitted work stays uncommitted, and staged changes stay staged.
    ///
    /// - Returns: The new commit's abbreviated hash.
    func commit(_ change: WorkingTreeChange, message: String) async throws(GitError) -> String

    /// Puts every file `change` touched back the way it was at its checkpoint.
    func revert(_ change: WorkingTreeChange) async throws(GitError)
}

/// The working tree as it was at one moment, kept as a git tree object.
public struct Checkpoint: Hashable, Sendable {
    public let repository: Repository
    /// The tree object holding every file that isn't ignored.
    public let tree: String

    public init(repository: Repository, tree: String) {
        self.repository = repository
        self.tree = tree
    }
}

/// One path a change touched, and how.
public struct ChangedPath: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case added
        case modified
        case deleted
    }

    public let status: Status
    public let path: String

    public init(status: Status, path: String) {
        self.status = status
        self.path = path
    }
}

/// The difference between a checkpoint and the working tree later on.
public struct WorkingTreeChange: Hashable, Sendable {
    public let checkpoint: Checkpoint
    /// The working tree when the change was read, as a tree object.
    public let tree: String
    /// The changed files, for showing.
    public let files: [FileDiff]
    /// Each changed path, for undoing.
    public let paths: [ChangedPath]
    /// Whether the change applies to the last commit without the uncommitted work around it, so it
    /// can be committed on its own.
    public let canCommitAlone: Bool
    /// The change as a binary-safe patch, for committing.
    let patch: Data

    public init(
        checkpoint: Checkpoint, tree: String, files: [FileDiff], paths: [ChangedPath], canCommitAlone: Bool,
        patch: Data = Data()
    ) {
        self.checkpoint = checkpoint
        self.tree = tree
        self.files = files
        self.paths = paths
        self.canCommitAlone = canCommitAlone
        self.patch = patch
    }

    public var isEmpty: Bool { paths.isEmpty }
    public var additions: Int { files.reduce(0) { $0 + $1.additions } }
    public var deletions: Int { files.reduce(0) { $0 + $1.deletions } }
}

extension WorkingTreeChange {
    /// The checkpoint and the tree after it name the change; the rest is read from them.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(checkpoint)
        hasher.combine(tree)
    }
}
