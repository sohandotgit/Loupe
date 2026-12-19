import Testing

@testable import DiffModel

struct DiffSourceTests {
    @Test func branchesWithSameRefsAreEqual() {
        #expect(DiffSource.branch(head: "feature", base: "main") == .branch(head: "feature", base: "main"))
        #expect(DiffSource.branch(head: "feature", base: "main") != .branch(head: "main", base: "feature"))
    }
}
