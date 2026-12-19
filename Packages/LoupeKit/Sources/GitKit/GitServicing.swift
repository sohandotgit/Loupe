import DiffModel
import Foundation

/// Reads repositories and their diffs.
///
/// Implemented by ``GitService``; tests and previews use fakes.
public protocol GitServicing: Sendable {
    /// Finds the repository containing `url`.
    func openRepository(at url: URL) async throws(GitError) -> Repository

    /// The checked-out branch, or `nil` when `HEAD` is detached.
    func currentBranch(in repository: Repository) async throws(GitError) -> String?

    /// Local and remote-tracking branch names, local first, such as `main` and `origin/main`.
    func branches(in repository: Repository) async throws(GitError) -> [String]

    /// The branch a pull request from `branch` would most likely target.
    func defaultBaseBranch(in repository: Repository, for branch: String?) async throws(GitError) -> String?

    /// Builds the diff for `source`: for the working tree, staged, unstaged and untracked changes.
    func snapshot(of source: DiffSource, in repository: Repository) async throws(GitError) -> DiffSnapshot
}
