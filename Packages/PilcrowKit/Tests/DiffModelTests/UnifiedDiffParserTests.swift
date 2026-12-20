import Testing

@testable import DiffModel

struct UnifiedDiffParserTests {
    private let parser = UnifiedDiffParser()

    @Test func parsesModifiedFile() throws {
        let diff = """
            diff --git a/Sources/Sync/SyncClient.swift b/Sources/Sync/SyncClient.swift
            index 3b18e51..a9c2f04 100644
            --- a/Sources/Sync/SyncClient.swift
            +++ b/Sources/Sync/SyncClient.swift
            @@ -38,4 +38,5 @@ func fetch(_ req: URLRequest) async throws -> Data {
               var attempt = 0
            -  let delay = 1.0
            +  let delay = pow(2, Double(attempt)) * base
            +  let jitter = Double.random(in: 0...0.3)
               do {
            -- removed line that looks like a header
            +--- added line that looks like a header

            """
        let files = parser.parse(diff)
        let file = try #require(files.first)
        #expect(files.count == 1)
        #expect(file.path == "Sources/Sync/SyncClient.swift")
        #expect(file.fileName == "SyncClient.swift")
        #expect(file.directory == "Sources/Sync")
        #expect(file.change == .modified)
        #expect(file.oldMode == "100644")
        #expect(file.additions == 3)
        #expect(file.deletions == 2)

        let hunk = try #require(file.hunks.first)
        #expect(hunk.oldStart == 38)
        #expect(hunk.newCount == 5)
        #expect(hunk.section == "func fetch(_ req: URLRequest) async throws -> Data {")
        #expect(hunk.lineRange == 0..<7)

        #expect(file.lines[0] == DiffLine(kind: .context, text: "  var attempt = 0", oldNumber: 38, newNumber: 38))
        #expect(file.lines[1] == DiffLine(kind: .deletion, text: "  let delay = 1.0", oldNumber: 39, newNumber: nil))
        #expect(file.lines[3].newNumber == 40)
        #expect(file.lines[4] == DiffLine(kind: .context, text: "  do {", oldNumber: 40, newNumber: 41))
        #expect(file.lines[5].text == "- removed line that looks like a header")
        #expect(file.lines[6].text == "--- added line that looks like a header")
    }

    @Test func parsesSeveralFilesAndHunks() {
        let diff = """
            diff --git a/a.txt b/a.txt
            --- a/a.txt
            +++ b/a.txt
            @@ -1 +1 @@
            -one
            +uno
            @@ -10,2 +10,2 @@ section
             ten
            -eleven
            +once
            diff --git a/b.txt b/b.txt
            --- a/b.txt
            +++ b/b.txt
            @@ -1,0 +2 @@
            +two
            """
        let files = parser.parse(diff)
        #expect(files.map(\.path) == ["a.txt", "b.txt"])
        #expect(files[0].hunks.map(\.lineRange) == [0..<2, 2..<5])
        #expect(files[1].lines == [DiffLine(kind: .addition, text: "two", oldNumber: nil, newNumber: 2)])
    }

    @Test func parsesAddedAndDeletedFiles() {
        let diff = """
            diff --git a/new.txt b/new.txt
            new file mode 100755
            index 0000000..e69de29
            --- /dev/null
            +++ b/new.txt
            @@ -0,0 +1 @@
            +hello
            \\ No newline at end of file
            diff --git a/old.txt b/old.txt
            deleted file mode 100644
            index e69de29..0000000
            --- a/old.txt
            +++ /dev/null
            @@ -1 +0,0 @@
            -bye
            """
        let files = parser.parse(diff)
        #expect(files[0].change == .added)
        #expect(files[0].oldPath == nil)
        #expect(files[0].newMode == "100755")
        #expect(files[0].lines.first?.hasNoNewlineAtEnd == true)
        #expect(files[1].change == .deleted)
        #expect(files[1].newPath == nil)
        #expect(files[1].path == "old.txt")
    }

    @Test func parsesRenameWithoutChanges() {
        let diff = """
            diff --git a/old name.txt b/new name.txt
            similarity index 100%
            rename from old name.txt
            rename to new name.txt
            """
        let file = parser.parse(diff)[0]
        #expect(file.change == .renamed)
        #expect(file.oldPath == "old name.txt")
        #expect(file.newPath == "new name.txt")
        #expect(file.hunks.isEmpty)
    }

    @Test func parsesBinaryAndModeChanges() {
        let diff = """
            diff --git a/logo with space.png b/logo with space.png
            index 1111111..2222222 100644
            Binary files a/logo with space.png and b/logo with space.png differ
            diff --git a/run.sh b/run.sh
            old mode 100644
            new mode 100755
            """
        let files = parser.parse(diff)
        #expect(files[0].path == "logo with space.png")
        #expect(files[0].content == .binary)
        #expect(files[1].path == "run.sh")
        #expect(files[1].hasModeChange)
    }

    @Test func decodesQuotedPaths() {
        let diff = """
            diff --git "a/tab\\there.txt" "b/tab\\there.txt"
            --- "a/tab\\there.txt"
            +++ "b/tab\\there.txt"
            @@ -1 +1 @@
            -a
            +b
            diff --git a/caf\\303\\251 b/caf\\303\\251
            """
        let files = parser.parse(diff)
        #expect(files[0].path == "tab\there.txt")
        #expect(PathText.unquote("\"caf\\303\\251\"") == "café")
    }

    @Test func listsConflictsWithoutHunks() {
        let diff = """
            diff --cc conflicted.txt
            index 1111111,2222222..0000000
            --- a/conflicted.txt
            +++ b/conflicted.txt
            @@@ -1,1 -1,1 +1,5 @@@
            ++<<<<<<< HEAD
            + ours
            ++=======
            + theirs
            ++>>>>>>> other
            """
        let files = parser.parse(diff)
        #expect(files.count == 1)
        #expect(files[0].path == "conflicted.txt")
        #expect(files[0].content == .conflicted)
        #expect(files[0].lines.isEmpty)
    }

    @Test func stripsCarriageReturns() {
        let diff = "diff --git a/w.txt b/w.txt\n--- a/w.txt\n+++ b/w.txt\n@@ -1 +1 @@\n-a\r\n+b\r\n"
        #expect(parser.parse(diff)[0].lines.map(\.text) == ["a", "b"])
    }

    @Test func emptyOutputHasNoFiles() {
        #expect(parser.parse("").isEmpty)
    }
}
