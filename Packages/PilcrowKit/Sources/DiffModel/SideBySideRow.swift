/// One row of the side-by-side view: a hunk's header, or a pair of lines shown next to each other.
public enum SideBySideRow: Hashable, Sendable {
    /// The header above a hunk, as an index into ``FileDiff/hunks``.
    case hunkHeader(Int)
    /// Lines shown on the left (old) and right (new) side, as indices into ``FileDiff/lines``.
    /// A side is `nil` where the other side was added or removed.
    case lines(left: Int?, right: Int?)
}

/// Lines up a file's old and new lines into rows, so both columns share one layout.
///
/// Context lines appear on both sides. In each block of changes, removed lines pair with added
/// lines in order, and the longer side continues against blank space.
public enum SideBySideAlignment {
    public static func rows(for file: FileDiff) -> [SideBySideRow] {
        var rows: [SideBySideRow] = []
        rows.reserveCapacity(file.lines.count + file.hunks.count)
        for (hunkIndex, hunk) in file.hunks.enumerated() {
            rows.append(.hunkHeader(hunkIndex))
            var deletions: [Int] = []
            var additions: [Int] = []
            for index in hunk.lineRange {
                switch file.lines[index].kind {
                case .deletion:
                    if !additions.isEmpty { flush(&deletions, &additions, into: &rows) }
                    deletions.append(index)
                case .addition:
                    additions.append(index)
                case .context:
                    flush(&deletions, &additions, into: &rows)
                    rows.append(.lines(left: index, right: index))
                }
            }
            flush(&deletions, &additions, into: &rows)
        }
        return rows
    }

    private static func flush(_ deletions: inout [Int], _ additions: inout [Int], into rows: inout [SideBySideRow]) {
        for offset in 0..<max(deletions.count, additions.count) {
            rows.append(
                .lines(
                    left: offset < deletions.count ? deletions[offset] : nil,
                    right: offset < additions.count ? additions[offset] : nil))
        }
        deletions.removeAll(keepingCapacity: true)
        additions.removeAll(keepingCapacity: true)
    }
}
