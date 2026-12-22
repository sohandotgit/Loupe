/// What a piece of code is, as far as its colour goes.
///
/// Deliberately few kinds, so the code stays calm: names, operators and punctuation keep the text colour.
public enum SyntaxToken: Hashable, Sendable, CaseIterable {
    case keyword
    case string
    case comment
    /// Numbers, booleans and other literal constants.
    case constant
    case type
    case function
    /// Attributes, annotations, macros, labels and tags.
    case attribute

    /// Capture names from the highlight queries, by their most general form; see ``init(captureName:)``.
    private static let tokensByCapture: [String: Self?] = [
        "keyword": .keyword, "include": .keyword, "conditional": .keyword, "repeat": .keyword,
        "exception": .keyword, "storageclass": .keyword, "import": .keyword, "media": .keyword,
        "charset": .keyword, "namespace": .keyword, "supports": .keyword, "keyframes": .keyword,
        "variable.builtin": .keyword,
        "string": .string, "character": .string, "escape": .constant, "string.special.key": nil,
        "comment": .comment,
        "number": .constant, "float": .constant, "boolean": .constant, "constant": .constant,
        "type": .type, "constructor": .type, "module": .type,
        "function": .function, "method": .function,
        "attribute": .attribute, "label": .attribute, "tag": .attribute, "annotation": .attribute,
        "function.macro": .attribute, "constant.macro": .attribute,
        "variable": nil, "property": nil, "operator": nil, "punctuation": nil, "embedded": nil,
    ]

    /// Captures that mark text for other tools, such as spell checking, and say nothing about its colour.
    static func isIgnored(captureName: String) -> Bool {
        captureName == "spell" || captureName == "nospell" || captureName.hasPrefix("_")
    }

    /// The token for a query capture name such as `keyword.function`, looked up from the most specific
    /// form to the most general, or `nil` when it keeps the text colour.
    public init?(captureName: String) {
        var name = Substring(captureName)
        while true {
            if let token = Self.tokensByCapture[String(name)] {
                guard let token else { return nil }
                self = token
                return
            }
            guard let dot = name.lastIndex(of: ".") else { return nil }
            name = name[..<dot]
        }
    }
}

/// A coloured stretch of text, in UTF-16 offsets.
public struct SyntaxSpan: Hashable, Sendable {
    public let range: Range<Int>
    public let token: SyntaxToken

    public init(range: Range<Int>, token: SyntaxToken) {
        self.range = range
        self.token = token
    }
}

extension SyntaxSpan {
    /// Splits spans over text joined from `lines` with line feeds into spans for each line.
    ///
    /// Offsets count from each line's start. Spans stay in order, so later ones still paint over earlier ones.
    public static func split(_ spans: [Self], lines: [String]) -> [[Self]] {
        var starts: [Int] = []
        starts.reserveCapacity(lines.count)
        var offset = 0
        for line in lines {
            starts.append(offset)
            offset += line.utf16.count + 1
        }
        var result = [[Self]](repeating: [], count: lines.count)
        for span in spans {
            // The last line starting at or before the span.
            var line = Self.lineIndex(of: span.range.lowerBound, in: starts)
            while line < lines.count, starts[line] < span.range.upperBound {
                let length = lines[line].utf16.count
                let lower = max(span.range.lowerBound - starts[line], 0)
                let upper = min(span.range.upperBound - starts[line], length)
                if lower < upper { result[line].append(Self(range: lower..<upper, token: span.token)) }
                line += 1
            }
        }
        return result
    }

    private static func lineIndex(of offset: Int, in starts: [Int]) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return max(low, 0)
    }
}
