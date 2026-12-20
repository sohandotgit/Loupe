/// The lines a question is about, with their text, independent of how they were drawn or selected.
///
/// It names lines by file path and line number rather than by index, so it still makes sense to an
/// agent, and after the diff is read again.
public struct DiffAnchor: Hashable, Sendable {
    public let path: String
    public let side: DiffSide
    /// Line numbers in the file on ``side``.
    public let lineNumbers: ClosedRange<Int>
    /// The selected code: whole lines, or the characters picked out of them.
    public let excerpt: String
    /// Whether ``excerpt`` is part of the lines rather than all of them.
    public let isPartial: Bool
    /// The hunks around the selection in unified diff form, so the agent sees what changed.
    public let diffContext: String

    public init(
        path: String, side: DiffSide, lineNumbers: ClosedRange<Int>, excerpt: String, isPartial: Bool,
        diffContext: String
    ) {
        self.path = path
        self.side = side
        self.lineNumbers = lineNumbers
        self.excerpt = excerpt
        self.isPartial = isPartial
        self.diffContext = diffContext
    }

    /// The file's last path component.
    public var fileName: String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    /// "Line 12" or "Lines 12–18".
    public var lineDescription: String {
        lineNumbers.count == 1
            ? "Line \(lineNumbers.lowerBound)" : "Lines \(lineNumbers.lowerBound)–\(lineNumbers.upperBound)"
    }
}

extension SideBySideDocument {
    /// Longest stretch of diff handed to an agent as context, in lines.
    static let diffContextLineLimit = 400

    /// The lines on the selection's side that it covers, as indices into ``FileDiff/lines``.
    public func lineIndices(of selection: DiffSelection) -> [Int] {
        let lines = file.lines
        guard !lines.isEmpty else { return [] }
        let span = max(selection.lineSpan.lowerBound, 0)...min(selection.lineSpan.upperBound, lines.count - 1)
        guard !span.isEmpty else { return [] }
        return span.filter { lines[$0].number(on: selection.side) != nil }
    }

    /// The selection's text and line numbers, or `nil` when it covers no characters.
    public func anchor(for selection: DiffSelection) -> DiffAnchor? {
        let indices = lineIndices(of: selection)
        let numbers = indices.compactMap { file.lines[$0].number(on: selection.side) }
        guard let first = numbers.first, let last = numbers.last, !selection.isEmpty else { return nil }

        let excerpt: String
        var isPartial = false
        if selection.granularity == .lines {
            excerpt = indices.map { file.lines[$0].text }.joined(separator: "\n")
        } else {
            var pieces: [String] = []
            for index in indices {
                let text = displayText[index]
                guard let offsets = selection.offsets(inLine: index, length: text.count) else { continue }
                if offsets.count < text.count { isPartial = true }
                let lower = text.index(text.startIndex, offsetBy: offsets.lowerBound)
                let upper = text.index(lower, offsetBy: offsets.count)
                pieces.append(String(text[lower..<upper]))
            }
            excerpt = pieces.joined(separator: "\n")
        }
        guard !excerpt.isEmpty else { return nil }
        return DiffAnchor(
            path: file.path, side: selection.side, lineNumbers: first...last, excerpt: excerpt, isPartial: isPartial,
            diffContext: diffContext(around: indices.first ?? 0, through: indices.last ?? 0))
    }

    /// The hunks holding lines `first` through `last`, as unified diff text.
    func diffContext(around first: Int, through last: Int) -> String {
        var output: [String] = []
        for hunk in file.hunks where hunk.lineRange.overlaps(first..<(last + 1)) {
            output.append(hunk.rangeDescription + (hunk.section.isEmpty ? "" : " " + hunk.section))
            for index in hunk.lineRange {
                let line = file.lines[index]
                let marker =
                    switch line.kind {
                    case .context: " "
                    case .addition: "+"
                    case .deletion: "-"
                    }
                output.append(marker + line.text)
            }
        }
        guard output.count > Self.diffContextLineLimit else { return output.joined(separator: "\n") }
        // Keep the lines nearest the selection: the hunk header, then a window around it.
        let header = output[0]
        let firstHunkStart = file.hunks.first { $0.lineRange.contains(first) }?.lineRange.lowerBound ?? first
        let center = first - firstHunkStart + 1
        let lower = max(1, center - Self.diffContextLineLimit / 2)
        let upper = min(output.count, lower + Self.diffContextLineLimit)
        return ([header, "…"] + output[lower..<upper] + ["…"]).joined(separator: "\n")
    }
}

extension SideBySideDocument {
    /// The whole lines `anchor` names, if this document still has them.
    public func selection(for anchor: DiffAnchor) -> DiffSelection? {
        guard file.path == anchor.path else { return nil }
        let indices = file.lines.indices.filter { index in
            file.lines[index].number(on: anchor.side).map(anchor.lineNumbers.contains) ?? false
        }
        guard let first = indices.first, let last = indices.last else { return nil }
        return .lines(first, last, side: anchor.side)
    }
}
