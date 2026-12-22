import DiffModel

/// The colours of one file's diff: for each of its lines, spans in columns of the line as drawn.
///
/// Columns count characters with tabs expanded, like ``SideBySideDocument/displayText``, so the diff
/// view can colour what it draws without measuring.
public struct DiffHighlights: Equatable, Sendable {
    public let fileID: FileDiff.ID
    /// Spans for each line, by index into ``FileDiff/lines``.
    public let lines: [[SyntaxSpan]]

    public init(fileID: FileDiff.ID, lines: [[SyntaxSpan]]) {
        self.fileID = fileID
        self.lines = lines
    }
}

extension SyntaxHighlighting {
    /// Colours a file's diff, or returns `nil` when its language isn't one Pilcrow colours.
    ///
    /// Each hunk's old and new lines are coloured as two separate pieces of code, so a removed line
    /// reads in the context of the old file and an added one in the new. Lines on both sides take the
    /// new side's colours. Runs off the caller's actor: splitting and measuring lines takes a moment
    /// for a large file.
    @concurrent
    public func highlight(_ file: FileDiff) async throws(HighlightingError) -> DiffHighlights? {
        guard file.content == .text, let language = SyntaxLanguage(path: file.path) else { return nil }
        var lines = [[SyntaxSpan]](repeating: [], count: file.lines.count)
        for hunk in file.hunks {
            for side in [DiffSide.old, .new] {
                let indices = hunk.lineRange.filter { file.lines[$0].number(on: side) != nil }
                guard !indices.isEmpty else { continue }
                let texts = indices.map { file.lines[$0].text }
                let spans = try await highlight(texts.joined(separator: "\n"), as: language)
                for (position, lineSpans) in SyntaxSpan.split(spans, lines: texts).enumerated() {
                    let index = indices[position]
                    if side == .old, file.lines[index].kind == .context { continue }
                    lines[index] = SyntaxSpan.columns(of: lineSpans, in: texts[position])
                }
            }
        }
        return DiffHighlights(fileID: file.id, lines: lines)
    }
}

extension SyntaxSpan {
    /// Spans in UTF-16 offsets of `line`, moved to columns of the line as drawn, with tabs expanded.
    static func columns(of spans: [Self], in line: String) -> [Self] {
        guard !spans.isEmpty else { return [] }
        // Plain ASCII without tabs is one column per UTF-16 unit already.
        if line.utf8.allSatisfy({ $0 < 0x80 && $0 != 0x09 }) { return spans }
        var columnAtOffset = [Int](repeating: 0, count: line.utf16.count + 1)
        var offset = 0
        var column = 0
        for character in line {
            let width = character == "\t" ? SideBySideDocument.tabWidth : 1
            let units = character.utf16.count
            for unit in 0..<units { columnAtOffset[offset + unit] = column }
            offset += units
            column += width
            columnAtOffset[offset] = column
        }
        return spans.compactMap { span in
            let lower = columnAtOffset[min(span.range.lowerBound, offset)]
            let upper = columnAtOffset[min(span.range.upperBound, offset)]
            return lower < upper ? Self(range: lower..<upper, token: span.token) : nil
        }
    }
}
