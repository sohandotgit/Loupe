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

extension LineWrapper {
    /// The character offset under `column` on visual line `visualLine` of `text`.
    ///
    /// Columns past the end of a visual line land at its end; visual lines past the last one land
    /// at the end of the text.
    public static func offset(in text: String, columns: Int, visualLine: Int, column: Int) -> Int {
        let segments = segments(of: text, columns: columns)
        guard visualLine >= 0 else { return 0 }
        guard visualLine < segments.count else { return text.count }
        let segment = segments[visualLine]
        let start = text.distance(from: text.startIndex, to: segment.lowerBound)
        let length = text.distance(from: segment.lowerBound, to: segment.upperBound)
        // A break after a space leaves the space at the segment's end; a click past it belongs before it.
        let endsInBreak =
            visualLine < segments.count - 1 && length > 0 && text[text.index(before: segment.upperBound)] == " "
        let usable = endsInBreak ? length - 1 : length
        return start + min(max(column, 0), usable)
    }

    /// Where the characters `offsets` of `text` are drawn: a column span on each visual line they touch.
    public static func columnSpans(
        of text: String, columns: Int, offsets: Range<Int>
    ) -> [(visualLine: Int, columns: Range<Int>)] {
        var spans: [(visualLine: Int, columns: Range<Int>)] = []
        var start = 0
        for (visualLine, segment) in segments(of: text, columns: columns).enumerated() {
            let length = text.distance(from: segment.lowerBound, to: segment.upperBound)
            let lower = max(offsets.lowerBound, start)
            let upper = min(offsets.upperBound, start + length)
            if lower < upper { spans.append((visualLine, (lower - start)..<(upper - start))) }
            start += length
            if start >= offsets.upperBound { break }
        }
        return spans
    }

    /// The word around `offset` in `text`: letters, digits and underscores, or a single other character.
    public static func wordRange(in text: String, around offset: Int) -> Range<Int> {
        let characters = Array(text)
        guard !characters.isEmpty else { return 0..<0 }
        let index = min(max(offset, 0), characters.count - 1)
        func isWord(_ character: Character) -> Bool { character.isLetter || character.isNumber || character == "_" }
        guard isWord(characters[index]) else { return index..<(index + 1) }
        var lower = index
        while lower > 0, isWord(characters[lower - 1]) { lower -= 1 }
        var upper = index + 1
        while upper < characters.count, isWord(characters[upper]) { upper += 1 }
        return lower..<upper
    }
}
