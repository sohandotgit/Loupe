import Testing

@testable import AgentKit

struct AgentKindTests {
    @Test(arguments: AgentKind.allCases)
    func hasExecutableAndDisplayName(kind: AgentKind) {
        #expect(!kind.executableName.isEmpty)
        #expect(!kind.displayName.isEmpty)
    }

    @Test func executablesAreDistinct() {
        let names = Set(AgentKind.allCases.map(\.executableName))
        #expect(names.count == AgentKind.allCases.count)
    }
}
