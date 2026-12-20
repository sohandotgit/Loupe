import Foundation

/// Parses `git diff` output in the unified format into ``FileDiff`` values.
///
/// Hunk bodies are consumed by the line counts in their `@@` header, so a removed line that
/// happens to start with `--- ` or `diff --git` is never mistaken for a new header. The parser
/// expects git's default `a/` and `b/` prefixes.
public struct UnifiedDiffParser: Sendable {
    public init() {}

    /// Parses raw `git diff` output.
    ///
    /// Invalid UTF-8 is replaced rather than rejected.
    public func parse(_ data: Data) -> [FileDiff] {
        parse(String(lossyUTF8: data))
    }

    public func parse(_ text: String) -> [FileDiff] {
        var files: [FileDiff] = []
        var file: FileBuilder?
        var hunk: HunkBuilder?

        // Split on bytes: as characters, "\r\n" is one grapheme and would never match "\n".
        for bytes in text.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false) {
            let rawLine = Substring(bytes)
            if Self.feed(rawLine, to: &hunk, of: &file) { continue }

            if rawLine.hasPrefix("diff --git ") {
                if let built = file?.build() { files.append(built) }
                file = FileBuilder(gitHeader: rawLine.dropFirst("diff --git ".count))
            } else if let path = rawLine.value(after: "diff --cc ") ?? rawLine.value(after: "diff --combined ") {
                // Combined diffs of unresolved merges can't be shown side by side; list the file without its hunks.
                if let built = file?.build() { files.append(built) }
                file = FileBuilder(conflictedPath: PathText.unquote(path))
            } else if rawLine.hasPrefix("@@ "), file != nil, let header = HunkBuilder(header: rawLine) {
                hunk = header.starting(at: file?.lines.count ?? 0)
            } else {
                file?.readHeaderLine(rawLine)
            }
        }
        if let hunk { file?.finish(hunk) }
        if let built = file?.build() { files.append(built) }
        return files
    }

    /// Gives a line to the hunk being read; returns `false` when the line belongs after the hunk.
    private static func feed(_ rawLine: Substring, to hunk: inout HunkBuilder?, of file: inout FileBuilder?) -> Bool {
        guard var current = hunk else { return false }
        if !current.isComplete {
            current.consume(rawLine, into: &file)
            hunk = current
            return true
        }
        if rawLine.hasPrefix("\\") {
            file?.markNoNewlineAtEnd()
            return true
        }
        file?.finish(current)
        hunk = nil
        return false
    }
}

private struct HunkBuilder {
    let oldStart: Int
    let oldCount: Int
    let newStart: Int
    let newCount: Int
    let section: String
    var firstLine = 0
    var oldRemaining: Int
    var newRemaining: Int
    var nextOld: Int
    var nextNew: Int

    /// Parses `@@ -a,b +c,d @@ section`.
    init?(header: Substring) {
        let parts = header.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: false)
        guard parts.count >= 4, parts[1].hasPrefix("-"), parts[2].hasPrefix("+"), parts[3].hasPrefix("@@"),
            let old = Self.range(parts[1].dropFirst()), let new = Self.range(parts[2].dropFirst())
        else { return nil }
        oldStart = old.start
        oldCount = old.count
        newStart = new.start
        newCount = new.count
        section = String(parts[3].dropFirst(2).drop { $0 == " " })
        oldRemaining = old.count
        newRemaining = new.count
        nextOld = old.start
        nextNew = new.start
    }

    private static func range(_ text: Substring) -> (start: Int, count: Int)? {
        let pieces = text.split(separator: ",", omittingEmptySubsequences: false)
        guard let start = Int(pieces[0]) else { return nil }
        guard pieces.count > 1 else { return (start, 1) }
        guard let count = Int(pieces[1]) else { return nil }
        return (start, count)
    }

    func starting(at line: Int) -> Self {
        var copy = self
        copy.firstLine = line
        return copy
    }

    var isComplete: Bool { oldRemaining <= 0 && newRemaining <= 0 }

    mutating func consume(_ rawLine: Substring, into file: inout FileBuilder?) {
        guard let marker = rawLine.first else {
            // Some tools strip the space from empty context lines.
            appendContext("", into: &file)
            return
        }
        let text = Self.content(rawLine.dropFirst())
        switch marker {
        case "+":
            file?.append(DiffLine(kind: .addition, text: text, oldNumber: nil, newNumber: nextNew))
            nextNew += 1
            newRemaining -= 1
        case "-":
            file?.append(DiffLine(kind: .deletion, text: text, oldNumber: nextOld, newNumber: nil))
            nextOld += 1
            oldRemaining -= 1
        case "\\":
            file?.markNoNewlineAtEnd()
        default:
            appendContext(text, into: &file)
        }
    }

    private mutating func appendContext(_ text: String, into file: inout FileBuilder?) {
        file?.append(DiffLine(kind: .context, text: text, oldNumber: nextOld, newNumber: nextNew))
        nextOld += 1
        nextNew += 1
        oldRemaining -= 1
        newRemaining -= 1
    }

    /// Drops a carriage return left by CRLF line endings.
    private static func content(_ text: Substring) -> String {
        text.last == "\r" ? String(text.dropLast()) : String(text)
    }
}

private struct FileBuilder {
    var oldPath: String?
    var newPath: String?
    var change: FileChange = .modified
    var content: FileContent = .text
    var oldMode: String?
    var newMode: String?
    var hunks: [Hunk] = []
    var lines: [DiffLine] = []

    init(gitHeader: Substring) {
        if let (old, new) = Self.paths(fromGitHeader: gitHeader) {
            oldPath = old
            newPath = new
        }
    }

    init(conflictedPath: String) {
        oldPath = conflictedPath
        newPath = conflictedPath
        content = .conflicted
    }

    mutating func readHeaderLine(_ line: Substring) {
        // A combined diff's body has two marker columns, so none of it can be read as a header.
        guard content != .conflicted, !readModeLine(line), !readPathLine(line) else { return }
        if line.hasPrefix("Binary files ") || line == "GIT binary patch" {
            content = .binary
        }
    }

    private mutating func readModeLine(_ line: Substring) -> Bool {
        if let mode = line.value(after: "new file mode ") {
            change = .added
            newMode = mode
        } else if let mode = line.value(after: "deleted file mode ") {
            change = .deleted
            oldMode = mode
        } else if let mode = line.value(after: "old mode ") {
            oldMode = mode
        } else if let mode = line.value(after: "new mode ") {
            newMode = mode
        } else if let mode = line.value(after: "index "), let space = mode.lastIndex(of: " ") {
            // `index abc..def 100644`: the mode is unchanged on both sides.
            let fileMode = String(mode[mode.index(after: space)...])
            oldMode = oldMode ?? fileMode
            newMode = newMode ?? fileMode
        } else {
            return false
        }
        return true
    }

    private mutating func readPathLine(_ line: Substring) -> Bool {
        if let path = line.value(after: "rename from ") {
            change = .renamed
            oldPath = PathText.unquote(path)
        } else if let path = line.value(after: "rename to ") {
            change = .renamed
            newPath = PathText.unquote(path)
        } else if let path = line.value(after: "copy from ") {
            change = .copied
            oldPath = PathText.unquote(path)
        } else if let path = line.value(after: "copy to ") {
            change = .copied
            newPath = PathText.unquote(path)
        } else if let path = line.value(after: "--- ") {
            oldPath = PathText.patchPath(path, prefix: "a/")
        } else if let path = line.value(after: "+++ ") {
            newPath = PathText.patchPath(path, prefix: "b/")
        } else {
            return false
        }
        return true
    }

    mutating func append(_ line: DiffLine) {
        lines.append(line)
    }

    mutating func markNoNewlineAtEnd() {
        guard !lines.isEmpty else { return }
        lines[lines.count - 1].hasNoNewlineAtEnd = true
    }

    mutating func finish(_ hunk: HunkBuilder) {
        hunks.append(
            Hunk(
                oldStart: hunk.oldStart, oldCount: hunk.oldCount, newStart: hunk.newStart, newCount: hunk.newCount,
                section: hunk.section, lineRange: hunk.firstLine..<lines.count))
    }

    func build() -> FileDiff {
        switch change {
        case .added:
            return FileDiff(
                oldPath: nil, newPath: newPath ?? oldPath, change: change, content: content, newMode: newMode,
                hunks: hunks, lines: lines)
        case .deleted:
            return FileDiff(
                oldPath: oldPath ?? newPath, newPath: nil, change: change, content: content, oldMode: oldMode,
                hunks: hunks, lines: lines)
        default:
            return FileDiff(
                oldPath: oldPath, newPath: newPath, change: change, content: content, oldMode: oldMode,
                newMode: newMode, hunks: hunks, lines: lines)
        }
    }

    /// Splits `a/old b/new`.
    ///
    /// Quoted paths are unambiguous; unquoted ones with spaces are split
    /// where both halves name the same file, which holds for everything but renames, and renames
    /// carry their paths on `rename from` and `rename to` lines anyway.
    static func paths(fromGitHeader header: Substring) -> (String, String)? {
        if header.hasPrefix("\"") {
            guard let (old, rest) = PathText.quotedPrefix(header) else { return nil }
            let new = rest.drop { $0 == " " }
            let newPath = new.hasPrefix("\"") ? PathText.quotedPrefix(new)?.0 : String(new)
            guard let newPath else { return nil }
            return (PathText.stripping("a/", from: old), PathText.stripping("b/", from: newPath))
        }
        guard header.hasPrefix("a/") else { return nil }
        let rest = header.dropFirst(2)
        if let quote = rest.range(of: " \"b/") {
            guard let (new, _) = PathText.quotedPrefix(rest[rest.index(after: quote.lowerBound)...]) else {
                return nil
            }
            return (String(rest[..<quote.lowerBound]), PathText.stripping("b/", from: new))
        }
        let characters = Array(rest)
        if characters.count >= 3, (characters.count - 3) % 2 == 0 {
            let half = (characters.count - 3) / 2
            let old = String(characters[..<half])
            if String(characters[half..<(half + 3)]) == " b/", String(characters[(half + 3)...]) == old {
                return (old, old)
            }
        }
        guard let split = rest.range(of: " b/", options: .backwards) else { return nil }
        return (String(rest[..<split.lowerBound]), String(rest[split.upperBound...]))
    }
}

extension Substring {
    fileprivate func value(after prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
