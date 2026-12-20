import Foundation
import Testing

@testable import ReviewFeature

@MainActor
struct CompletionTriggerTests {
    private let text = "let workingTree = 1 // wor" as NSString

    @Test func suggestionsWaitUntilTheCaretEndsTheName() {
        // Caret after "wor" inside "workingTree": the name carries on, so no list.
        #expect(CodeTextView.Coordinator.continuesName(after: 7, in: text))
        // Caret at the end of the text and before a space: the name ends there.
        #expect(!CodeTextView.Coordinator.continuesName(after: text.length, in: text))
        #expect(!CodeTextView.Coordinator.continuesName(after: 15, in: text))
    }

    @Test func theNameBeingTypedIsFoundWhole() {
        let name = CodeTextView.Coordinator.name(around: 7, in: text)
        #expect(text.substring(with: name) == "workingTree")
        let end = CodeTextView.Coordinator.name(around: text.length, in: text)
        #expect(text.substring(with: end) == "wor")
        #expect(CodeTextView.Coordinator.name(around: 17, in: text).length == 0)
    }
}
