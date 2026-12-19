/// A finished, read-only diff, built off the main thread and handed to the UI whole.
public struct DiffSnapshot: Equatable, Sendable {
    public let source: DiffSource
    /// Files sorted by path.
    public let files: [FileDiff]
    /// Commits on the head since the merge base, for a branch diff.
    public let commitCount: Int?
    /// The newest of those commits, newest first; at most ``maximumListedCommits``.
    public let commits: [CommitSummary]

    /// Branches with more commits list only the newest ones.
    public static let maximumListedCommits = 200

    public init(source: DiffSource, files: [FileDiff], commitCount: Int? = nil, commits: [CommitSummary] = []) {
        self.source = source
        self.files = files
        self.commitCount = commitCount
        self.commits = commits
    }

    public var additions: Int { files.reduce(0) { $0 + $1.additions } }
    public var deletions: Int { files.reduce(0) { $0 + $1.deletions } }
}
