import Foundation
import Testing

@testable import DiffModel

struct UntrackedFileTests {
    @Test func everyLineIsAnAddition() throws {
        let file = FileDiff.untracked(path: "notes/todo.md", data: Data("one\ntwo\n".utf8))
        #expect(file.change == .untracked)
        #expect(file.additions == 2)
        #expect(file.lines.map(\.newNumber) == [1, 2])
        #expect(file.lines.last?.hasNoNewlineAtEnd == false)
        let hunk = try #require(file.hunks.first)
        #expect(hunk.newCount == 2)
    }

    @Test func marksMissingFinalNewline() {
        let file = FileDiff.untracked(path: "a", data: Data("one".utf8))
        #expect(file.lines.last?.hasNoNewlineAtEnd == true)
    }

    @Test func detectsBinaryAndEmptyFiles() {
        #expect(FileDiff.untracked(path: "a", data: Data([0x89, 0x50, 0x00, 0x47])).content == .binary)
        let empty = FileDiff.untracked(path: "a", data: Data())
        #expect(empty.content == .text)
        #expect(empty.hunks.isEmpty)
    }

    @Test func skipsHugeFiles() {
        let data = Data(count: FileDiff.maximumShownByteCount + 1)
        #expect(FileDiff.untracked(path: "a", data: data).content == .tooLarge(byteCount: data.count))
    }
}

extension UntrackedFileTests {
    @Test func keepsLinesWithWindowsLineEndingsApart() {
        let file = FileDiff.untracked(path: "a", data: Data("one\r\ntwo\r\n".utf8))
        #expect(file.lines.map(\.text) == ["one", "two"])
    }
}
