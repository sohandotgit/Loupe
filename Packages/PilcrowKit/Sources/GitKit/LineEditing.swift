import DiffModel
import Foundation

/// Rewrites lines of a file in the working tree, for edits the reviewer types into the diff.
public protocol LineEditing: Sendable {
    /// Replaces `lines` in the working tree with `text`, keeping the file's line endings.
    ///
    /// Nothing is written unless the file still holds the lines as the diff showed them, so an edit
    /// made elsewhere since is never overwritten. Empty `text` removes the lines.
    func replace(_ lines: EditableLines, with text: String, in repository: Repository) async throws(GitError)

    /// The text of the file at `path` in the working tree, such as for suggesting words while editing it.
    func contents(of path: String, in repository: Repository) async throws(GitError) -> String
}

extension GitService: LineEditing {
    public func contents(of path: String, in repository: Repository) async throws(GitError) -> String {
        let url = repository.rootURL.appending(path: path, directoryHint: .notDirectory)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw .couldNotRead(path: path, reason: error.localizedDescription)
        }
        guard let text = String(data: data, encoding: .utf8) else { throw .notText(path: path) }
        return text
    }

    public func replace(_ lines: EditableLines, with text: String, in repository: Repository) async throws(GitError) {
        let url = repository.rootURL.appending(path: lines.path, directoryHint: .notDirectory)
        let contents: String
        do {
            let data = try Data(contentsOf: url)
            guard let decoded = String(data: data, encoding: .utf8) else { throw GitError.notText(path: lines.path) }
            contents = decoded
        } catch let error as GitError {
            throw error
        } catch {
            throw .couldNotWrite(path: lines.path, reason: error.localizedDescription)
        }
        guard let edited = Self.replacing(lines, with: text, in: contents) else {
            throw .fileChangedOnDisk(path: lines.path)
        }
        do {
            // Written in place rather than atomically, so the file keeps its permissions and identity.
            try Data(edited.utf8).write(to: url)
        } catch {
            throw .couldNotWrite(path: lines.path, reason: error.localizedDescription)
        }
    }

    /// `contents` with `lines` replaced by `text`, or `nil` when it no longer holds those lines.
    static func replacing(_ lines: EditableLines, with text: String, in contents: String) -> String? {
        let ending = contents.contains("\r\n") ? "\r\n" : "\n"
        let endsWithNewline = contents.hasSuffix("\n")
        // "\r\n" is one character to Swift, so it's turned into "\n" before splitting.
        var fileLines = Self.lines(of: contents)
        if endsWithNewline { fileLines.removeLast() }
        let range = (lines.lineNumbers.lowerBound - 1)..<lines.lineNumbers.upperBound
        guard range.lowerBound >= 0, range.upperBound <= fileLines.count,
            Array(fileLines[range]) == lines.lines.map(withoutCarriageReturn)
        else { return nil }
        let replacement =
            text.isEmpty
            ? [] : Self.lines(of: text)
        fileLines.replaceSubrange(range, with: replacement)
        guard !fileLines.isEmpty else { return "" }
        return fileLines.joined(separator: ending) + (endsWithNewline ? ending : "")
    }
}

extension GitService {
    fileprivate static func lines(of text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map(withoutCarriageReturn)
    }
}

private func withoutCarriageReturn(_ line: String) -> String {
    line.hasSuffix("\r") ? String(line.dropLast()) : line
}
