import DiffModel
import Testing

@testable import GitKit

struct DiffCommandTests {
    @Test func workingTreeComparesAgainstHead() {
        let arguments = DiffCommand(source: .workingTree).arguments
        #expect(arguments.first == "diff")
        #expect(arguments.last == "HEAD")
    }

    @Test func branchUsesMergeBase() {
        let arguments = DiffCommand(source: .branch(head: "feature", base: "main")).arguments
        #expect(arguments.last == "main...feature")
    }

    @Test func revisionsComeAfterEndOfOptions() throws {
        let arguments = DiffCommand(source: .branch(head: "-x", base: "main")).arguments
        let marker = try #require(arguments.firstIndex(of: "--end-of-options"))
        #expect(marker == arguments.count - 2)
    }

    @Test func outputIsPlainUnifiedDiff() {
        let arguments = DiffCommand(source: .workingTree).arguments
        #expect(arguments.contains("--no-color"))
        #expect(arguments.contains("--no-ext-diff"))
        #expect(arguments.contains("--no-textconv"))
    }
}
