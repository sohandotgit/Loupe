import Foundation

extension FileDiff {
    /// Files larger than this are listed but not shown.
    public static let maximumShownByteCount = 2 * 1024 * 1024

    /// Builds the diff of a new, untracked file: every line is an addition.
    ///
    /// - Parameters:
    ///   - path: The path relative to the repository root.
    ///   - data: The file's contents.
    public static func untracked(path: String, data: Data) -> FileDiff {
        if data.count > maximumShownByteCount {
            return FileDiff(oldPath: nil, newPath: path, change: .untracked, content: .tooLarge(byteCount: data.count))
        }
        // Git's own test: a NUL byte in the first 8000 bytes means binary.
        if data.prefix(8000).contains(0) {
            return FileDiff(oldPath: nil, newPath: path, change: .untracked, content: .binary)
        }
        let text = String(lossyUTF8: data)
        guard !text.isEmpty else {
            return FileDiff(oldPath: nil, newPath: path, change: .untracked)
        }
        var pieces = text.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).map(
            Substring.init)
        let endsWithNewline = pieces.last?.isEmpty == true
        if endsWithNewline { pieces.removeLast() }
        var lines: [DiffLine] = []
        lines.reserveCapacity(pieces.count)
        for (index, piece) in pieces.enumerated() {
            let text = piece.last == "\r" ? String(piece.dropLast()) : String(piece)
            lines.append(DiffLine(kind: .addition, text: text, oldNumber: nil, newNumber: index + 1))
        }
        if !endsWithNewline { lines[lines.count - 1].hasNoNewlineAtEnd = true }
        let hunk = Hunk(
            oldStart: 0, oldCount: 0, newStart: 1, newCount: lines.count, section: "", lineRange: 0..<lines.count)
        return FileDiff(oldPath: nil, newPath: path, change: .untracked, hunks: [hunk], lines: lines)
    }
}
