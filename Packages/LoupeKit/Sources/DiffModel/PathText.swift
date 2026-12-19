/// Path spellings in git's patch headers.
enum PathText {
    /// The path from a `---` or `+++` line, or `nil` for `/dev/null`.
    static func patchPath(_ text: String, prefix: String) -> String? {
        // GNU diff puts a tab and a timestamp after names with spaces; git may add the tab alone.
        let name = text.firstIndex(of: "\t").map { String(text[..<$0]) } ?? text
        if name == "/dev/null" { return nil }
        return stripping(prefix, from: unquote(name))
    }

    static func stripping(_ prefix: String, from path: String) -> String {
        path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }

    /// Decodes a C-style quoted path such as `"caf\303\251.txt"`; returns other text unchanged.
    static func unquote(_ text: String) -> String {
        guard text.hasPrefix("\""), let (path, _) = quotedPrefix(Substring(text)) else { return text }
        return path
    }

    /// Reads one quoted string from the start of `text` and returns it with whatever follows.
    static func quotedPrefix(_ text: Substring) -> (String, Substring)? {
        guard text.first == "\"" else { return nil }
        var bytes: [UInt8] = []
        var index = text.utf8.index(after: text.utf8.startIndex)
        let utf8 = text.utf8
        while index < utf8.endIndex {
            let byte = utf8[index]
            if byte == UInt8(ascii: "\"") {
                let rest = Substring(utf8[utf8.index(after: index)...])
                return (String(lossyUTF8: bytes), rest)
            }
            if byte == UInt8(ascii: "\\") {
                index = utf8.index(after: index)
                guard index < utf8.endIndex else { return nil }
                let escaped = utf8[index]
                if let digit = octalDigit(escaped) {
                    var value = Int(digit)
                    for _ in 0..<2 {
                        let next = utf8.index(after: index)
                        guard next < utf8.endIndex, let more = octalDigit(utf8[next]) else { break }
                        value = value * 8 + Int(more)
                        index = next
                    }
                    bytes.append(UInt8(truncatingIfNeeded: value))
                } else {
                    bytes.append(unescaped(escaped))
                }
            } else {
                bytes.append(byte)
            }
            index = utf8.index(after: index)
        }
        return nil
    }

    private static func octalDigit(_ byte: UInt8) -> UInt8? {
        (UInt8(ascii: "0")...UInt8(ascii: "7")).contains(byte) ? byte - UInt8(ascii: "0") : nil
    }

    private static func unescaped(_ byte: UInt8) -> UInt8 {
        switch byte {
        case UInt8(ascii: "n"): UInt8(ascii: "\n")
        case UInt8(ascii: "t"): UInt8(ascii: "\t")
        case UInt8(ascii: "r"): UInt8(ascii: "\r")
        case UInt8(ascii: "a"): 0x07
        case UInt8(ascii: "b"): 0x08
        case UInt8(ascii: "f"): 0x0C
        case UInt8(ascii: "v"): 0x0B
        default: byte
        }
    }
}
