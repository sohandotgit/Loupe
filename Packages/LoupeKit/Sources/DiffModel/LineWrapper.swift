/// Soft-wraps a line of monospaced text to a fixed number of columns.
///
/// Every character counts as one column, so wrapping is pure arithmetic on the string and the
/// same result is used to measure rows and to draw them.
public enum LineWrapper {
    /// The ranges of `text` that make up each visual line.
    ///
    /// Breaks after a space where possible,
    /// and inside a word only when the word is longer than a line. Always returns at least one range.
    public static func segments(of text: String, columns: Int) -> [Range<String.Index>] {
        let columns = max(columns, 1)
        // Fast path: UTF-8 length bounds the character count from above.
        if text.utf8.count <= columns { return [text.startIndex..<text.endIndex] }

        var segments: [Range<String.Index>] = []
        var start = text.startIndex
        var width = 0
        var lastBreak: String.Index?
        var index = text.startIndex
        while index < text.endIndex {
            if width == columns {
                let end = lastBreak.flatMap { $0 > start ? $0 : nil } ?? index
                segments.append(start..<end)
                start = end
                lastBreak = nil
                width = text.distance(from: start, to: index)
            }
            let next = text.index(after: index)
            if text[index] == " " { lastBreak = next }
            width += 1
            index = next
        }
        segments.append(start..<text.endIndex)
        return segments
    }

    /// The number of visual lines `text` takes at `columns`.
    public static func lineCount(of text: String, columns: Int) -> Int {
        if text.utf8.count <= max(columns, 1) { return 1 }
        return segments(of: text, columns: columns).count
    }
}
