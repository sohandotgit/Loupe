/// One commit on a branch, as listed under the sidebar.
public struct CommitSummary: Identifiable, Hashable, Sendable {
    /// The full object name.
    public let id: String
    /// The first line of the message.
    public let subject: String

    public init(id: String, subject: String) {
        self.id = id
        self.subject = subject
    }

    /// The abbreviated name shown next to the subject.
    public var shortID: String { String(id.prefix(7)) }

    /// Parses `git log --format=%H%x00%s` output: one commit per line, name and subject split by NUL.
    public static func parse(log: String) -> [CommitSummary] {
        log.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\0", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty else { return nil }
            return CommitSummary(id: String(parts[0]), subject: String(parts[1]))
        }
    }
}
