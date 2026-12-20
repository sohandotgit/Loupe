import Foundation

/// Everything the side-by-side view needs for one file, prepared off the main thread.
public struct SideBySideDocument: Identifiable, Sendable {
    /// Spaces a tab expands to.
    public static let tabWidth = 4

    /// Tells views when they are handed a different document, without comparing contents.
    public let id = UUID()
    public let file: FileDiff
    public let rows: [SideBySideRow]
    /// Each line's text as drawn: tabs expanded, so every character is one column.
    public let displayText: [String]
    /// The row each line is drawn in, by index into ``FileDiff/lines``.
    public let rowOfLine: [Int]

    public init(file: FileDiff) {
        self.file = file
        rows = SideBySideAlignment.rows(for: file)
        var rowOfLine = [Int](repeating: 0, count: file.lines.count)
        for (row, content) in rows.enumerated() {
            guard case .lines(let left, let right) = content else { continue }
            if let left { rowOfLine[left] = row }
            if let right { rowOfLine[right] = row }
        }
        self.rowOfLine = rowOfLine
        let tab = String(repeating: " ", count: Self.tabWidth)
        displayText = file.lines.map { line in
            line.text.contains("\t") ? line.text.replacingTabs(with: tab) : line.text
        }
    }
}

extension SideBySideDocument {
    /// The line on `side` in `row`, if that side has one.
    public func line(inRow row: Int, side: DiffSide) -> Int? {
        guard rows.indices.contains(row), case .lines(let left, let right) = rows[row] else { return nil }
        return side == .old ? left : right
    }
}

extension String {
    fileprivate func replacingTabs(with spaces: String) -> String {
        var result = ""
        result.reserveCapacity(utf8.count)
        for character in self {
            if character == "\t" { result += spaces } else { result.append(character) }
        }
        return result
    }
}
