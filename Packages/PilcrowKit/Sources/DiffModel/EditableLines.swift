/// Whole lines of a file's new version that the reviewer can rewrite by hand.
public struct EditableLines: Hashable, Sendable {
    public let path: String
    /// Line numbers in the file as it is now.
    public let lineNumbers: ClosedRange<Int>
    /// The lines' text as the diff shows it, to check the file still holds them before writing.
    public let lines: [String]
    /// The characters the reviewer picked within ``text``, as UTF-16 offsets.
    ///
    /// Only set when they selected text rather than whole lines. The editor opens with these characters
    /// selected, ready to be typed over.
    public let selectedRange: Range<Int>?

    public init(path: String, lineNumbers: ClosedRange<Int>, lines: [String], selectedRange: Range<Int>? = nil) {
        self.path = path
        self.lineNumbers = lineNumbers
        self.lines = lines
        self.selectedRange = selectedRange
    }

    /// The lines as one block of text, the editor's starting point.
    public var text: String { lines.joined(separator: "\n") }

    /// "Line 12" or "Lines 12–18".
    public var lineDescription: String {
        lineNumbers.count == 1
            ? "Line \(lineNumbers.lowerBound)" : "Lines \(lineNumbers.lowerBound)–\(lineNumbers.upperBound)"
    }
}

extension SideBySideDocument {
    /// The whole new-version lines a selection covers, or `nil` when it can't be edited: it's on the
    /// old side, or the file has no new text version.
    public func editableLines(for selection: DiffSelection) -> EditableLines? {
        guard selection.side == .new, file.content == .text, file.change != .deleted else { return nil }
        let indices = lineIndices(of: selection)
        let numbers = indices.compactMap { file.lines[$0].newNumber }
        guard let first = numbers.first, let last = numbers.last, last - first + 1 == numbers.count else {
            return nil
        }
        return EditableLines(
            path: file.path, lineNumbers: first...last, lines: indices.map { file.lines[$0].text },
            selectedRange: selection.granularity == .text ? selectedRange(of: selection, in: indices) : nil)
    }

    /// Where a text selection falls in the lines' joined text, in UTF-16 offsets.
    ///
    /// The selection counts characters as drawn, with tabs expanded, so each line maps back to its own text.
    private func selectedRange(of selection: DiffSelection, in indices: [Int]) -> Range<Int>? {
        var lower: Int?
        var upper = 0
        var lineStart = 0
        for (position, index) in indices.enumerated() {
            if position > 0 { lineStart += 1 }  // The newline between lines.
            let text = file.lines[index].text
            if let columns = selection.offsets(inLine: index, length: displayText[index].count) {
                let start = text.utf16Offset(atColumn: columns.lowerBound, roundingUp: false)
                let end = text.utf16Offset(atColumn: columns.upperBound, roundingUp: true)
                if lower == nil { lower = lineStart + start }
                upper = lineStart + end
            }
            lineStart += text.utf16.count
        }
        guard let lower, upper >= lower else { return nil }
        return lower..<upper
    }
}

extension String {
    /// The UTF-16 offset of the character `column` columns in.
    ///
    /// Tabs are drawn ``SideBySideDocument/tabWidth`` wide. A column inside a tab moves to the tab's
    /// start, or to its end when `roundingUp`.
    fileprivate func utf16Offset(atColumn column: Int, roundingUp: Bool) -> Int {
        var columns = 0
        var offset = 0
        for character in self {
            guard columns < column else { break }
            let width = character == "\t" ? SideBySideDocument.tabWidth : 1
            if columns + width > column {
                if roundingUp { offset += character.utf16.count }
                break
            }
            columns += width
            offset += character.utf16.count
        }
        return offset
    }
}
