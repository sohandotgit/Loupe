/// Whole lines of a file's new version that the reviewer can rewrite by hand.
public struct EditableLines: Hashable, Sendable {
    public let path: String
    /// Line numbers in the file as it is now.
    public let lineNumbers: ClosedRange<Int>
    /// The lines' text as the diff shows it, to check the file still holds them before writing.
    public let lines: [String]

    public init(path: String, lineNumbers: ClosedRange<Int>, lines: [String]) {
        self.path = path
        self.lineNumbers = lineNumbers
        self.lines = lines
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
        return EditableLines(path: file.path, lineNumbers: first...last, lines: indices.map { file.lines[$0].text })
    }
}
