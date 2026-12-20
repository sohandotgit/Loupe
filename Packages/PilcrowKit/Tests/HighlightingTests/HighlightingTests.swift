import DiffModel
import Testing

@testable import Highlighting

struct HighlightingTests {
    private let highlighter = SyntaxHighlighter()

    private func tokens(_ text: String, as language: SyntaxLanguage) async throws -> [String: SyntaxToken] {
        let spans = try await highlighter.highlight(text, as: language)
        let utf16 = Array(text.utf16)
        var result: [String: SyntaxToken] = [:]
        for span in spans {
            let piece = String(decoding: utf16[span.range], as: UTF16.self)
            result[piece] = span.token
        }
        return result
    }

    @Test func picksLanguagesFromExtensions() {
        #expect(SyntaxLanguage(path: "Sources/App/Main.swift") == .swift)
        #expect(SyntaxLanguage(path: "web/App.TSX") == .tsx)
        #expect(SyntaxLanguage(path: "config.yml") == .yaml)
        #expect(SyntaxLanguage(path: "README.md") == nil)
        #expect(SyntaxLanguage(path: ".gitignore") == nil)
        #expect(SyntaxLanguage(path: "Makefile") == nil)
    }

    @Test func mapsCaptureNamesFromSpecificToGeneral() {
        #expect(SyntaxToken(captureName: "keyword.function") == .keyword)
        #expect(SyntaxToken(captureName: "function.method.call") == .function)
        #expect(SyntaxToken(captureName: "function.macro") == .attribute)
        #expect(SyntaxToken(captureName: "variable.builtin") == .keyword)
        #expect(SyntaxToken(captureName: "variable.parameter") == nil)
        #expect(SyntaxToken(captureName: "string.special.key") == nil)
        #expect(SyntaxToken(captureName: "unknown") == nil)
    }

    @Test func coloursSwift() async throws {
        let colours = try await tokens(
            """
            // Note
            struct Point { let x: Int = 42; func describe() -> String { "x" } }
            """, as: .swift)
        #expect(colours["// Note"] == .comment)
        #expect(colours["struct"] == .keyword)
        #expect(colours["Int"] == .type)
        #expect(colours["42"] == .constant)
        #expect(colours["describe"] == .function)
        #expect(colours["Point"] == .type)
    }

    @Test(arguments: SyntaxLanguage.allCases)
    func everyLanguagesRulesLoad(language: SyntaxLanguage) async throws {
        _ = try await highlighter.highlight("x", as: language)
    }

    @Test func coloursTypeScriptWithJavaScriptRules() async throws {
        let colours = try await tokens("const total: number = sum(1, 2) // done", as: .typescript)
        #expect(colours["const"] == .keyword)
        #expect(colours["number"] == .type)
        #expect(colours["sum"] == .function)
        #expect(colours["// done"] == .comment)
    }

    @Test func splitsSpansIntoLines() {
        let spans = [
            SyntaxSpan(range: 0..<3, token: .keyword),
            SyntaxSpan(range: 2..<9, token: .string),
        ]
        let lines = SyntaxSpan.split(spans, lines: ["let", "", "abcd"])
        #expect(lines[0] == [SyntaxSpan(range: 0..<3, token: .keyword), SyntaxSpan(range: 2..<3, token: .string)])
        #expect(lines[1].isEmpty)
        #expect(lines[2] == [SyntaxSpan(range: 0..<4, token: .string)])
    }

    @Test func movesSpansPastTabsToColumns() {
        let spans = [SyntaxSpan(range: 1..<4, token: .keyword)]
        #expect(SyntaxSpan.columns(of: spans, in: "\tlet x") == [SyntaxSpan(range: 4..<7, token: .keyword)])
        #expect(SyntaxSpan.columns(of: spans, in: "plain") == spans)
        #expect(
            SyntaxSpan.columns(of: [SyntaxSpan(range: 3..<4, token: .string)], in: "é😀ab")
                == [SyntaxSpan(range: 2..<3, token: .string)])
    }

    @Test func coloursEachSideOfADiff() async throws {
        let file = UnifiedDiffParser().parse(
            """
            diff --git a/a.py b/a.py
            --- a/a.py
            +++ b/a.py
            @@ -1,2 +1,2 @@
             import os
            -x = 1
            +x = "one"

            """)[0]
        let highlights = try #require(try await highlighter.highlight(file))
        #expect(highlights.fileID == "a.py")
        #expect(highlights.lines[0].contains(SyntaxSpan(range: 0..<6, token: .keyword)))
        #expect(highlights.lines[1].contains(SyntaxSpan(range: 4..<5, token: .constant)))
        #expect(highlights.lines[2].contains(SyntaxSpan(range: 4..<9, token: .string)))
    }
}

struct CompletionTests {
    @Test func suggestsNamesFromTheFileMostUsedFirst() {
        let index = CompletionIndex(
            text: "let totalCount = 1\nlet totalSum = totalCount + 2\nprint(totalCount, Total)", keywords: ["toggle"])
        #expect(index.completions(for: "to") == ["totalCount", "totalSum", "toggle", "Total"])
        #expect(index.completions(for: "t").isEmpty)
        #expect(index.completions(for: "totalSum").isEmpty)
        #expect(index.completions(for: "tot", alsoIn: "let totem = 3") == ["totalCount", "totalSum", "totem", "Total"])
    }

    @Test func ignoresNumbersAndSplitsOnPunctuation() {
        #expect(CompletionIndex.wordCounts(in: "a.bc(12, x_y3) $el 9ab") == ["bc": 1, "x_y3": 1, "$el": 1])
    }

    @Test func readsKeywordsFromTheRules() async throws {
        let keywords = try await SyntaxHighlighter().keywords(of: .swift)
        #expect(keywords.contains("func"))
        #expect(keywords.contains("guard"))
        #expect(!keywords.contains("("))
    }
}
