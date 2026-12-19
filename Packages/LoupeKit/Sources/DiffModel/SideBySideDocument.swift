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

    public init(file: FileDiff) {
        self.file = file
        rows = SideBySideAlignment.rows(for: file)
        let tab = String(repeating: " ", count: Self.tabWidth)
        displayText = file.lines.map { line in
            line.text.contains("\t") ? line.text.replacingTabs(with: tab) : line.text
        }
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
