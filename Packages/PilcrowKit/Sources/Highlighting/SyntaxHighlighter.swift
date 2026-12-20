import Foundation
import SwiftTreeSitter

/// Colours code, off the main thread.
public protocol SyntaxHighlighting: Sendable {
    /// The coloured stretches of `text`, ordered so that each one paints over those before it.
    func highlight(_ text: String, as language: SyntaxLanguage) async throws(HighlightingError) -> [SyntaxSpan]

    /// The language's keywords, for suggesting while typing.
    func keywords(of language: SyntaxLanguage) async throws(HighlightingError) -> [String]
}

/// Why code couldn't be coloured.
public enum HighlightingError: Error, Equatable, Sendable, LocalizedError {
    /// The colouring rules for a language are missing from the app or don't fit its parser.
    case rulesUnavailable(SyntaxLanguage, reason: String)
    /// The parser gave up on the text.
    case parseFailed(SyntaxLanguage)

    public var errorDescription: String? {
        switch self {
        case .rulesUnavailable(let language, let reason):
            "Pilcrow couldn’t load its colouring rules for \(language.rawValue): \(reason)"
        case .parseFailed(let language):
            "Pilcrow couldn’t read this \(language.rawValue) code to colour it."
        }
    }
}

/// Colours code with tree-sitter: parses the text, then runs the language's highlight query over the tree.
///
/// A parse of a few hundred lines takes well under a millisecond, so text is parsed whole each time
/// rather than edited incrementally. Each language's query is compiled once, on first use.
public actor SyntaxHighlighter: SyntaxHighlighting {
    /// Longer text keeps the plain text colour: past this, colour isn't worth the time.
    public static let maximumLength = 1_000_000

    private let parser = Parser()
    private var queries: [SyntaxLanguage: Query] = [:]
    private var keywordsByLanguage: [SyntaxLanguage: [String]] = [:]

    public init() {}

    public func highlight(_ text: String, as language: SyntaxLanguage) throws(HighlightingError) -> [SyntaxSpan] {
        guard !text.isEmpty, text.utf16.count <= Self.maximumLength else { return [] }
        let query = try query(for: language)
        do {
            try parser.setLanguage(language.parser)
        } catch {
            throw .rulesUnavailable(language, reason: String(describing: error))
        }
        guard let tree = parser.parse(text) else { throw .parseFailed(language) }

        // Where patterns capture the same text, the later pattern is the more specific one and wins,
        // even when it leaves the text plain.
        var winners: [Range<Int>: (pattern: Int, token: SyntaxToken?)] = [:]
        var order: [Range<Int>] = []
        let matches = query.execute(in: tree).resolve(with: .init(string: text))
        for match in matches {
            for capture in match.captures {
                let range = capture.range.location..<(capture.range.location + capture.range.length)
                guard !range.isEmpty, let name = capture.name, !SyntaxToken.isIgnored(captureName: name) else {
                    continue
                }
                let token = SyntaxToken(captureName: name)
                if let existing = winners[range] {
                    if match.patternIndex >= existing.pattern { winners[range] = (match.patternIndex, token) }
                } else {
                    winners[range] = (match.patternIndex, token)
                    order.append(range)
                }
            }
        }
        return Self.layered(
            order.compactMap { range in winners[range]?.token.map { SyntaxSpan(range: range, token: $0) } })
    }

    /// The words the language's highlight rules name literally, such as `"func"` or `"return"`: its keywords.
    public func keywords(of language: SyntaxLanguage) throws(HighlightingError) -> [String] {
        if let keywords = keywordsByLanguage[language] { return keywords }
        guard let rules = try String(bytes: queryData(for: language), encoding: .utf8) else {
            throw .rulesUnavailable(language, reason: "the query file isn’t UTF-8")
        }
        var keywords = Set<String>()
        var remainder = Substring(rules)
        while let open = remainder.firstIndex(of: "\"") {
            let afterOpen = remainder.index(after: open)
            guard let close = remainder[afterOpen...].firstIndex(of: "\"") else { break }
            let word = remainder[afterOpen..<close]
            if word.count >= CompletionIndex.minimumPrefixLength,
                word.unicodeScalars.allSatisfy(CompletionIndex.isIdentifier),
                word.first?.isLetter == true
            {
                keywords.insert(String(word))
            }
            remainder = remainder[remainder.index(after: close)...]
        }
        let sorted = keywords.sorted()
        keywordsByLanguage[language] = sorted
        return sorted
    }

    /// Spans in painting order: by start, and outer before inner, so a string's interpolation paints
    /// over the string around it.
    static func layered(_ spans: [SyntaxSpan]) -> [SyntaxSpan] {
        spans.sorted { lhs, rhs in
            lhs.range.lowerBound != rhs.range.lowerBound
                ? lhs.range.lowerBound < rhs.range.lowerBound : lhs.range.count > rhs.range.count
        }
    }

    private func query(for language: SyntaxLanguage) throws(HighlightingError) -> Query {
        if let query = queries[language] { return query }
        let data = try queryData(for: language)
        do {
            let query = try Query(language: language.parser, data: data)
            queries[language] = query
            return query
        } catch {
            throw .rulesUnavailable(language, reason: String(describing: error))
        }
    }

    private func queryData(for language: SyntaxLanguage) throws(HighlightingError) -> Data {
        guard
            let url = Bundle.module.url(forResource: language.rawValue, withExtension: "scm", subdirectory: "Queries")
        else { throw .rulesUnavailable(language, reason: "the query file is missing") }
        do {
            return try Data(contentsOf: url)
        } catch {
            throw .rulesUnavailable(language, reason: error.localizedDescription)
        }
    }
}
