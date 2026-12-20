import Foundation
import SwiftTreeSitter
import TreeSitterBash
import TreeSitterC
import TreeSitterCSS
import TreeSitterGo
import TreeSitterJSON
import TreeSitterJavaScript
import TreeSitterPython
import TreeSitterRust
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// A language Pilcrow can colour, picked from a file's extension.
public enum SyntaxLanguage: String, CaseIterable, Hashable, Sendable {
    case swift
    case javascript
    case typescript
    case tsx
    case python
    case go
    case rust
    case json
    case c
    case css
    case yaml
    case bash

    private static let languagesByExtension: [String: Self] = [
        "swift": .swift,
        "js": .javascript, "jsx": .javascript, "mjs": .javascript, "cjs": .javascript,
        "ts": .typescript, "mts": .typescript, "cts": .typescript,
        "tsx": .tsx,
        "py": .python, "pyi": .python,
        "go": .go,
        "rs": .rust,
        "json": .json, "jsonc": .json,
        "c": .c, "h": .c,
        "css": .css,
        "yml": .yaml, "yaml": .yaml,
        "sh": .bash, "bash": .bash, "zsh": .bash,
    ]

    /// The language of a file at `path`, or `nil` when Pilcrow doesn't colour it.
    public init?(path: String) {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return nil }
        guard let language = Self.languagesByExtension[name[name.index(after: dot)...].lowercased()] else {
            return nil
        }
        self = language
    }

    /// The tree-sitter parser.
    var parser: Language {
        switch self {
        case .swift: Language(tree_sitter_swift())
        case .javascript: Language(tree_sitter_javascript())
        case .typescript: Language(tree_sitter_typescript())
        case .tsx: Language(tree_sitter_tsx())
        case .python: Language(tree_sitter_python())
        case .go: Language(tree_sitter_go())
        case .rust: Language(tree_sitter_rust())
        case .json: Language(tree_sitter_json())
        case .c: Language(tree_sitter_c())
        case .css: Language(tree_sitter_css())
        case .yaml: Language(tree_sitter_yaml())
        case .bash: Language(tree_sitter_bash())
        }
    }
}
