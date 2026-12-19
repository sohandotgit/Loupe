import DiffModel

/// Builds the `git diff` invocation for a ``DiffSource``.
///
/// Output is always plain unified diff, so the parser never sees colour codes,
/// external diff tools or a user's custom diff config.
public struct DiffCommand: Hashable, Sendable {
    public let source: DiffSource

    public init(source: DiffSource) {
        self.source = source
    }

    /// Arguments to pass to the `git` executable.
    public var arguments: [String] {
        let options = [
            "diff",
            "--no-color",
            "--no-ext-diff",
            "--no-textconv",
            "--find-renames",
            "--end-of-options",
        ]
        switch source {
        case .workingTree:
            return options + ["HEAD"]
        case .branch(let head, let base):
            // Three dots: compare against the merge base, not the tip of `base`.
            return options + ["\(base)...\(head)"]
        }
    }
}
