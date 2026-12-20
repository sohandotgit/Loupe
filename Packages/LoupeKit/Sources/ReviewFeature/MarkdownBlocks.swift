import Foundation

/// Splits an agent's Markdown answer into the blocks the thread draws differently.
///
/// Inline styles (bold, code spans, links) are left to `AttributedString`; this only finds what it
/// can't: code blocks, headings and list items. An unclosed code block, as while an answer is still
/// streaming, runs to the end.
enum MarkdownBlock: Hashable {
    case paragraph(String)
    case heading(String)
    /// A list item with its marker, such as "•" or "2.".
    case listItem(marker: String, text: String)
    case code(language: String, text: String)

    static func parse(_ markdown: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [Substring] = []
        var code: (language: String, lines: [Substring])?

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph = []
        }

        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.drop { $0 == " " }
            if trimmed.hasPrefix("```") {
                if let open = code {
                    blocks.append(.code(language: open.language, text: open.lines.joined(separator: "\n")))
                    code = nil
                } else {
                    flushParagraph()
                    code = (String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces), [])
                }
            } else if code != nil {
                code?.lines.append(line)
            } else if trimmed.isEmpty {
                flushParagraph()
            } else if trimmed.hasPrefix("#") {
                flushParagraph()
                blocks.append(.heading(String(trimmed.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if let item = listItem(trimmed) {
                flushParagraph()
                blocks.append(item)
            } else {
                paragraph.append(line)
            }
        }
        flushParagraph()
        if let open = code { blocks.append(.code(language: open.language, text: open.lines.joined(separator: "\n"))) }
        return blocks
    }

    private static func listItem(_ line: Substring) -> MarkdownBlock? {
        for bullet in ["- ", "* ", "+ "] where line.hasPrefix(bullet) {
            return .listItem(marker: "•", text: String(line.dropFirst(2)))
        }
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return .listItem(marker: digits + ".", text: String(rest.dropFirst(2)))
    }
}
