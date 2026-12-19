/// A finished, read-only diff, built off the main thread and handed to the UI whole.
public struct DiffSnapshot: Equatable, Sendable {
    public let source: DiffSource
    /// Files sorted by path.
    public let files: [FileDiff]
    /// Commits on the head since the merge base, for a branch diff.
    public let commitCount: Int?

    public init(source: DiffSource, files: [FileDiff], commitCount: Int? = nil) {
        self.source = source
        self.files = files
        self.commitCount = commitCount
    }

    public var additions: Int { files.reduce(0) { $0 + $1.additions } }
    public var deletions: Int { files.reduce(0) { $0 + $1.deletions } }
}
