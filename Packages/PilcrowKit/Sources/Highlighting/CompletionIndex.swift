/// Words to suggest while editing code: the names in the file being edited and its language's keywords.
///
/// Built once off the main actor when the editor opens; looking up a prefix is a scan of a few
/// thousand words at most, quick enough for every keystroke.
public struct CompletionIndex: Sendable {
    /// The fewest characters typed before words are suggested.
    public static let minimumPrefixLength = 2

    /// Every word, most used first.
    private let words: [String]
    private let known: Set<String>

    /// - Parameters:
    ///   - text: The code the names come from, usually the whole file.
    ///   - keywords: The language's keywords, suggested even when the file doesn't use them yet.
    public init(text: String, keywords: [String] = []) {
        var counts = Self.wordCounts(in: text)
        for keyword in keywords where counts[keyword] == nil { counts[keyword] = 0 }
        words = counts.sorted { lhs, rhs in lhs.value != rhs.value ? lhs.value > rhs.value : lhs.key < rhs.key }
            .map(\.key)
        known = Set(words)
    }

    /// Words that start with `prefix`, most used first, with those matching its case ahead of the rest.
    ///
    /// Words in `text`, such as the editor's own text, come in too, so names just typed are offered.
    public func completions(for prefix: String, alsoIn text: String = "", limit: Int = 40) -> [String] {
        guard prefix.count >= Self.minimumPrefixLength else { return [] }
        let local = Self.wordCounts(in: text).keys.filter { !known.contains($0) }.sorted()
        var exact: [String] = []
        var folded: [String] = []
        let lowered = prefix.lowercased()
        for word in words + local where word != prefix && word.count > prefix.count {
            if word.hasPrefix(prefix) {
                exact.append(word)
            } else if word.lowercased().hasPrefix(lowered) {
                folded.append(word)
            }
            if exact.count >= limit { break }
        }
        return Array((exact + folded).prefix(limit))
    }

    /// How often each identifier of two or more characters appears in `text`.
    static func wordCounts(in text: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        var current = String.UnicodeScalarView()
        func finish() {
            if current.count >= Self.minimumPrefixLength, let first = current.first,
                !("0"..."9").contains(first)
            {
                counts[String(current), default: 0] += 1
            }
            current.removeAll(keepingCapacity: true)
        }
        for scalar in text.unicodeScalars {
            if isIdentifier(scalar) { current.append(scalar) } else { finish() }
        }
        finish()
        return counts
    }

    /// Whether `scalar` can be part of a name: letters, digits, `_` and `$`.
    public static func isIdentifier(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "_" || scalar == "$" || scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)
    }
}
