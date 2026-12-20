import Testing

@testable import DiffModel

struct SelectionTests {
    /// Rows: header, (0,0) context, (1,3) old one/new one, (2,nil) old two, (4,4) tail.
    private let document = SideBySideDocument(
        file: UnifiedDiffParser().parse(
            """
            diff --git a/Sources/f.swift b/Sources/f.swift
            --- a/Sources/f.swift
            +++ b/Sources/f.swift
            @@ -10,4 +10,3 @@ func run()
             same
            -old one
            -old two
            +new one
             tail

            """)[0])

    @Test func mapsLinesToRows() {
        #expect(document.rowOfLine == [1, 2, 3, 2, 4])
        #expect(document.line(inRow: 3, side: .old) == 2)
        #expect(document.line(inRow: 3, side: .new) == nil)
        #expect(document.line(inRow: 0, side: .new) == nil)
    }

    @Test func wholeLinesOnTheNewSideSkipRemovedLines() throws {
        let selection = DiffSelection.lines(4, 0, side: .new)
        #expect(document.lineIndices(of: selection) == [0, 3, 4])
        let anchor = try #require(document.anchor(for: selection))
        #expect(anchor.path == "Sources/f.swift")
        #expect(anchor.fileName == "f.swift")
        #expect(anchor.lineNumbers == 10...12)
        #expect(anchor.lineDescription == "Lines 10–12")
        #expect(anchor.excerpt == "same\nnew one\ntail")
        #expect(!anchor.isPartial)
        #expect(anchor.diffContext.hasPrefix("@@ -10,4 +10,3 @@ func run()\n same\n-old one"))
    }

    @Test func wholeLinesOnTheOldSide() throws {
        let anchor = try #require(document.anchor(for: .lines(1, 2, side: .old)))
        #expect(anchor.lineNumbers == 11...12)
        #expect(anchor.excerpt == "old one\nold two")
        #expect(anchor.side == .old)
    }

    @Test func textAcrossLines() throws {
        let selection = DiffSelection(
            side: .old, granularity: .text,
            anchor: DiffTextPosition(line: 2, offset: 3), head: DiffTextPosition(line: 1, offset: 4))
        #expect(selection.offsets(inLine: 1, length: 7) == 4..<7)
        #expect(selection.offsets(inLine: 2, length: 7) == 0..<3)
        let anchor = try #require(document.anchor(for: selection))
        #expect(anchor.excerpt == "one\nold")
        #expect(anchor.isPartial)
        #expect(anchor.lineDescription == "Lines 11–12")
    }

    @Test func anEmptyTextSelectionHasNoAnchor() {
        let position = DiffTextPosition(line: 1, offset: 2)
        let selection = DiffSelection(side: .old, granularity: .text, anchor: position, head: position)
        #expect(selection.isEmpty)
        #expect(document.anchor(for: selection) == nil)
    }

    @Test func aSelectionWithNoLinesOnItsSideHasNoAnchor() {
        #expect(document.anchor(for: .lines(3, 3, side: .old)) == nil)
    }

    @Test(arguments: [
        // text, columns, visual line, column, expected offset
        ("abcdefghij", 4, 0, 2, 2),
        ("abcdefghij", 4, 1, 0, 4),
        ("abcdefghij", 4, 2, 9, 10),
        ("abcdefghij", 4, 5, 0, 10),
        ("aaaa bbbb", 5, 0, 9, 4),
        ("aaaa bbbb", 5, 1, 2, 7),
        ("short", 40, 0, -3, 0),
    ])
    func findsTheOffsetUnderAColumn(text: String, columns: Int, visualLine: Int, column: Int, expected: Int) {
        #expect(LineWrapper.offset(in: text, columns: columns, visualLine: visualLine, column: column) == expected)
    }

    @Test func spansWrappedText() {
        let spans = LineWrapper.columnSpans(of: "abcdefghij", columns: 4, offsets: 2..<9)
        #expect(spans.map(\.visualLine) == [0, 1, 2])
        #expect(spans.map(\.columns) == [2..<4, 0..<4, 0..<1])
    }

    @Test func findsWords() {
        #expect(LineWrapper.wordRange(in: "let total_count = 3", around: 6) == 4..<15)
        #expect(LineWrapper.wordRange(in: "a + b", around: 2) == 2..<3)
        #expect(LineWrapper.wordRange(in: "", around: 0) == 0..<0)
        #expect(LineWrapper.wordRange(in: "end", around: 9) == 0..<3)
    }
}

extension SelectionTests {
    @Test func findsAnAnchorsLinesAgain() throws {
        let anchor = try #require(document.anchor(for: .lines(3, 4, side: .new)))
        #expect(document.selection(for: anchor) == .lines(3, 4, side: .new))
        let elsewhere = DiffAnchor(
            path: "Other.swift", side: .new, lineNumbers: 1...2, excerpt: "", isPartial: false, diffContext: "")
        #expect(document.selection(for: elsewhere) == nil)
    }

    @Test func editableLinesAreTheWholeNewLines() throws {
        let lines = try #require(document.editableLines(for: .lines(0, 4, side: .new)))
        #expect(lines.path == "Sources/f.swift")
        #expect(lines.lineNumbers == 10...12)
        #expect(lines.lines == ["same", "new one", "tail"])
        #expect(lines.text == "same\nnew one\ntail")
        #expect(document.editableLines(for: .lines(0, 4, side: .old)) == nil)
    }

    @Test func editableLinesKeepTheSelectedText() throws {
        let selection = DiffSelection(
            side: .new, granularity: .text, anchor: DiffTextPosition(line: 0, offset: 2),
            head: DiffTextPosition(line: 3, offset: 3))
        let lines = try #require(document.editableLines(for: selection))
        #expect(lines.text == "same\nnew one")
        #expect(lines.selectedRange == 2..<8)
        #expect(document.editableLines(for: .lines(0, 4, side: .new))?.selectedRange == nil)
    }

    @Test func editableLinesMapDrawnColumnsPastTabs() throws {
        let tabbed = SideBySideDocument(
            file: UnifiedDiffParser().parse(
                """
                diff --git a/t.go b/t.go
                --- a/t.go
                +++ b/t.go
                @@ -1 +1 @@
                -x
                +\tvalue := 1

                """)[0])
        // Columns 0-4 are the tab and "v"; 2 is inside the tab, so the selection starts at the tab.
        let insideTab = DiffSelection(
            side: .new, granularity: .text, anchor: DiffTextPosition(line: 1, offset: 2),
            head: DiffTextPosition(line: 1, offset: 9))
        #expect(try #require(tabbed.editableLines(for: insideTab)).selectedRange == 0..<6)
        let afterTab = DiffSelection(
            side: .new, granularity: .text, anchor: DiffTextPosition(line: 1, offset: 4),
            head: DiffTextPosition(line: 1, offset: 9))
        #expect(try #require(tabbed.editableLines(for: afterTab)).selectedRange == 1..<6)
    }
}
