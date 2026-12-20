import Testing

@testable import DiffModel

struct SideBySideTests {
    private func file(_ body: String) -> FileDiff {
        UnifiedDiffParser().parse("diff --git a/f b/f\n--- a/f\n+++ b/f\n" + body)[0]
    }

    @Test func pairsRemovedLinesWithAddedLines() {
        let file = file(
            """
            @@ -1,5 +1,5 @@
             same
            -old one
            -old two
            +new one
             tail
            -gone
            +added a
            +added b
            """)
        #expect(
            SideBySideAlignment.rows(for: file) == [
                .hunkHeader(0),
                .lines(left: 0, right: 0),
                .lines(left: 1, right: 3),
                .lines(left: 2, right: nil),
                .lines(left: 4, right: 4),
                .lines(left: 5, right: 6),
                .lines(left: nil, right: 7),
            ])
    }

    @Test func startsANewBlockAfterAdditions() {
        let file = file(
            """
            @@ -1,2 +1,2 @@
            -a
            +b
            -c
            +d
            """)
        #expect(
            SideBySideAlignment.rows(for: file).dropFirst() == [.lines(left: 0, right: 1), .lines(left: 2, right: 3)])
    }

    @Test func expandsTabs() {
        let document = SideBySideDocument(file: file("@@ -1 +1 @@\n-\tx\n+y\n"))
        #expect(document.displayText[0] == "    x")
    }

    @Test(arguments: [
        ("short", 10, ["short"]),
        ("aaaa bbbb", 5, ["aaaa ", "bbbb"]),
        ("ab cdef", 4, ["ab ", "cdef"]),
        ("abcdefghij", 4, ["abcd", "efgh", "ij"]),
        ("", 4, [""]),
    ])
    func wrapsAtSpacesThenInsideWords(text: String, columns: Int, expected: [String]) {
        let segments = LineWrapper.segments(of: text, columns: columns).map { String(text[$0]) }
        #expect(segments == expected)
        #expect(LineWrapper.lineCount(of: text, columns: columns) == expected.count)
    }

    @Test func layoutStacksRowsAndFindsThem() {
        let document = SideBySideDocument(
            file: file("@@ -1,2 +1,2 @@\n-short\n+this line wraps onto two\n same\n"))
        let layout = SideBySideLayout(
            document: document, columns: 16, metrics: .init(lineHeight: 20, hunkHeaderHeight: 30))
        #expect(layout.offsets == [0, 30, 70, 90])
        #expect(layout.totalHeight == 90)
        #expect(layout.row(at: 0) == 0)
        #expect(layout.row(at: 29.9) == 0)
        #expect(layout.row(at: 30) == 1)
        #expect(layout.row(at: 500) == 2)
        #expect(layout.rows(overlapping: 35, 75) == 1..<3)
        #expect(layout.rows(overlapping: 90, 120).isEmpty)
    }
}
