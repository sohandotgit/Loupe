import Testing

@testable import DiffModel

struct PathFilterTests {
    @Test(arguments: [
        ("Sources/Sync/SyncClient.swift", "", true),
        ("Sources/Sync/SyncClient.swift", "sscl", true),
        ("Sources/Sync/SyncClient.swift", "SYNC client", true),
        ("Sources/Sync/SyncClient.swift", "clientsync", false),
        ("README.md", "readme.md", true),
        ("README.md", "x", false),
    ])
    func matchesCharactersInOrder(path: String, query: String, expected: Bool) {
        #expect(PathFilter.matches(path, query: query) == expected)
    }

    @Test func parsesCommitLog() {
        let commits = CommitSummary.parse(log: "abc123\u{0}Add retry\ndef456\u{0}Fix: a\u{0}b\n")
        #expect(commits.map(\.subject) == ["Add retry", "Fix: a\u{0}b"])
        #expect(commits.first?.shortID == "abc123")
    }
}
