import DiffModel
import Testing

@testable import ReviewFeature

@MainActor
struct MarkdownAndPromptTests {
    @Test func splitsBlocks() {
        let blocks = MarkdownBlock.parse(
            """
            ## Why

            It **retries**
            with backoff.

            - first
            2. second
            ```swift
            let x = 1

            ```
            """)
        #expect(
            blocks == [
                .heading("Why"),
                .paragraph("It **retries**\nwith backoff."),
                .listItem(marker: "•", text: "first"),
                .listItem(marker: "2.", text: "second"),
                .code(language: "swift", text: "let x = 1\n"),
            ])
    }

    @Test func anUnclosedCodeBlockRunsToTheEnd() {
        #expect(MarkdownBlock.parse("Look:\n```\nlet y") == [.paragraph("Look:"), .code(language: "", text: "let y")])
    }

    @Test func theOpeningPromptCarriesTheCodeAndQuestion() {
        let anchor = DiffAnchor(
            path: "App/Model.swift", side: .old, lineNumbers: 3...3, excerpt: "let a = 1", isPartial: true,
            diffContext: "@@ -1,3 +1,3 @@\n-let a = 1")
        let prompt = AskPrompt.opening(question: "Why remove it?", anchor: anchor)
        #expect(prompt.contains("File: App/Model.swift"))
        #expect(prompt.contains("Selected text from line 3 of the old version"))
        #expect(prompt.contains("```swift\nlet a = 1\n```"))
        #expect(prompt.contains("```diff\n@@ -1,3 +1,3 @@\n-let a = 1\n```"))
        #expect(prompt.hasSuffix("Question: Why remove it?"))
    }

    @Test func longExcerptsAreCut() {
        let excerpt = (1...400).map { "line \($0)" }.joined(separator: "\n")
        let anchor = DiffAnchor(
            path: "Makefile", side: .new, lineNumbers: 1...400, excerpt: excerpt, isPartial: false, diffContext: "")
        let prompt = AskPrompt.opening(question: "?", anchor: anchor)
        #expect(prompt.contains("line 300\n```"))
        #expect(!prompt.contains("line 301"))
        #expect(prompt.contains("Only the first 300 of 400 lines are shown"))
        #expect(AskPrompt.language(of: "Makefile").isEmpty)
    }
}
