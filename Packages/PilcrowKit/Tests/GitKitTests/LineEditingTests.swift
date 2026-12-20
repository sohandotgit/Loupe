import DiffModel
import Foundation
import Testing

@testable import GitKit

struct LineEditingTests {
    private let lines = EditableLines(path: "a.swift", lineNumbers: 2...3, lines: ["  let b = 2", "  let c = 3"])

    @Test func replacesTheLinesAndKeepsTheRest() {
        let contents = "func f() {\n  let b = 2\n  let c = 3\n}\n"
        let edited = GitService.replacing(lines, with: "  let b = 20\n  let c = 30\n  let d = 40", in: contents)
        #expect(edited == "func f() {\n  let b = 20\n  let c = 30\n  let d = 40\n}\n")
    }

    @Test func keepsWindowsLineEndingsAndAMissingFinalNewline() {
        let contents = "func f() {\r\n  let b = 2\r\n  let c = 3\r\n}"
        #expect(GitService.replacing(lines, with: "  let bc = 5", in: contents) == "func f() {\r\n  let bc = 5\r\n}")
    }

    @Test func emptyTextRemovesTheLines() {
        let contents = "func f() {\n  let b = 2\n  let c = 3\n}\n"
        #expect(GitService.replacing(lines, with: "", in: contents) == "func f() {\n}\n")
    }

    @Test func refusesWhenTheFileChangedSinceTheDiff() {
        #expect(GitService.replacing(lines, with: "x", in: "func f() {\n  let b = 99\n  let c = 3\n}\n") == nil)
        #expect(GitService.replacing(lines, with: "x", in: "one line\n") == nil)
    }

    @Test func writesTheFileInPlace() async throws {
        let repo = try TemporaryRepository()
        try repo.write("a.swift", "func f() {\n  let b = 2\n  let c = 3\n}\n")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: repo.url.appending(path: "a.swift").path)
        let service = GitService()
        let repository = try await service.openRepository(at: repo.url)

        try await service.replace(lines, with: "  let bc = 5", in: repository)
        #expect(try repo.read("a.swift") == "func f() {\n  let bc = 5\n}\n")
        let permissions =
            try FileManager.default.attributesOfItem(
                atPath: repo.url.appending(path: "a.swift").path)[.posixPermissions] as? Int
        #expect(permissions == 0o755)

        await #expect(throws: GitError.fileChangedOnDisk(path: "a.swift")) {
            try await service.replace(lines, with: "again", in: repository)
        }
    }
}
