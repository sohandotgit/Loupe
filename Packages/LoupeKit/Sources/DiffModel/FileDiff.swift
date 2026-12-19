/// One file's changes, parsed from `git diff` output or built from an untracked file.
///
/// Lines are stored flat in ``lines``; each ``Hunk`` points at a range of them, so building and
/// scrolling a large diff touches one array instead of a tree of small objects.
public struct FileDiff: Identifiable, Equatable, Sendable {
    /// Stable within a snapshot: the new path, or the old path for a deleted file.
    public let id: String
    /// The path before the change, or `nil` for an added or untracked file.
    public let oldPath: String?
    /// The path after the change, or `nil` for a deleted file.
    public let newPath: String?
    public let change: FileChange
    public let content: FileContent
    /// File modes such as `100644`, when git reports them.
    public let oldMode: String?
    public let newMode: String?
    public let hunks: [Hunk]
    public let lines: [DiffLine]
    public let additions: Int
    public let deletions: Int

    public init(
        oldPath: String?,
        newPath: String?,
        change: FileChange,
        content: FileContent = .text,
        oldMode: String? = nil,
        newMode: String? = nil,
        hunks: [Hunk] = [],
        lines: [DiffLine] = []
    ) {
        self.id = newPath ?? oldPath ?? ""
        self.oldPath = oldPath
        self.newPath = newPath
        self.change = change
        self.content = content
        self.oldMode = oldMode
        self.newMode = newMode
        self.hunks = hunks
        self.lines = lines
        var additions = 0
        var deletions = 0
        for line in lines {
            switch line.kind {
            case .addition: additions += 1
            case .deletion: deletions += 1
            case .context: break
            }
        }
        self.additions = additions
        self.deletions = deletions
    }

    /// The path shown to the user: the new path, or the old one for a deleted file.
    public var path: String { id }

    /// The last path component, such as `SyncClient.swift`.
    public var fileName: String {
        guard let slash = path.lastIndex(of: "/") else { return path }
        return String(path[path.index(after: slash)...])
    }

    /// The folder holding the file, such as `Sources/Sync`, or an empty string at the root.
    public var directory: String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    /// Whether the file's mode changed, such as becoming executable.
    public var hasModeChange: Bool {
        guard let oldMode, let newMode else { return false }
        return oldMode != newMode
    }
}

/// How a file changed.
public enum FileChange: Hashable, Sendable {
    case added
    case deleted
    case modified
    case renamed
    case copied
    /// A new file git doesn't track yet.
    case untracked
}

/// What can be shown for a file's contents.
public enum FileContent: Hashable, Sendable {
    case text
    case binary
    /// Too large to show; the size is in bytes.
    case tooLarge(byteCount: Int)
    /// An unresolved merge conflict, which git reports as a combined diff.
    case conflicted
    /// The file couldn't be read, with the reason.
    case unreadable(reason: String)
}

/// One contiguous block of changes, introduced by an `@@` line.
public struct Hunk: Hashable, Sendable {
    public let oldStart: Int
    public let oldCount: Int
    public let newStart: Int
    public let newCount: Int
    /// The text after the closing `@@`, usually the enclosing function or type.
    public let section: String
    /// The hunk's lines, as indices into ``FileDiff/lines``.
    public let lineRange: Range<Int>

    public init(oldStart: Int, oldCount: Int, newStart: Int, newCount: Int, section: String, lineRange: Range<Int>) {
        self.oldStart = oldStart
        self.oldCount = oldCount
        self.newStart = newStart
        self.newCount = newCount
        self.section = section
        self.lineRange = lineRange
    }

    /// The range header as git writes it, such as `@@ -38,13 +38,14 @@`.
    public var rangeDescription: String {
        "@@ -\(oldStart),\(oldCount) +\(newStart),\(newCount) @@"
    }
}

/// One line of a hunk.
public struct DiffLine: Hashable, Sendable {
    public enum Kind: UInt8, Hashable, Sendable {
        case context
        case addition
        case deletion
    }

    public let kind: Kind
    /// The line's text without the leading marker or the line break.
    public let text: String
    /// The line number in the old file, for context and deleted lines.
    public let oldNumber: Int?
    /// The line number in the new file, for context and added lines.
    public let newNumber: Int?
    /// Whether git marked this line with `\ No newline at end of file`.
    public internal(set) var hasNoNewlineAtEnd: Bool

    public init(kind: Kind, text: String, oldNumber: Int?, newNumber: Int?, hasNoNewlineAtEnd: Bool = false) {
        self.kind = kind
        self.text = text
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.hasNoNewlineAtEnd = hasNoNewlineAtEnd
    }
}
