import DiffModel

/// Builds the `git diff` invocation for a ``DiffSource``.
///
/// Output is always plain unified diff with `a/` and `b/` prefixes, so the parser never sees
/// colour codes, external diff tools or a user's custom diff config.
public struct DiffCommand: Hashable, Sendable {
    public let source: DiffSource
    /// What the working tree is compared with: `HEAD`, or the empty tree in a repository with no commits.
    public let workingTreeBase: String

    public init(source: DiffSource, workingTreeBase: String = "HEAD") {
        self.source = source
        self.workingTreeBase = workingTreeBase
    }

    /// Arguments to pass to the `git` executable.
    public var arguments: [String] {
        let options = [
            "diff",
            "--no-color",
            "--no-ext-diff",
            "--no-textconv",
            "--no-relative",
            "--find-renames",
            "--submodule=short",
            "--src-prefix=a/",
            "--dst-prefix=b/",
            "--end-of-options",
        ]
        switch source {
        case .workingTree:
            // Against a commit, `git diff` shows staged and unstaged changes together.
            return options + [workingTreeBase]
        case .branch(let head, let base):
            // Three dots: compare against the merge base, not the tip of `base`.
            return options + ["\(base)...\(head)"]
        }
    }
}
