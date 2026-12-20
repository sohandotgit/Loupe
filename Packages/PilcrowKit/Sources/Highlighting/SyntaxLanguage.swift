import Foundation
import SwiftTreeSitter
import TreeSitterSwift

/// A language Pilcrow can colour, picked from a file's extension.
///
/// Swift only for now, to keep the app small. Adding a language is a grammar package, its query
/// file in `Queries` and a case here.
public enum SyntaxLanguage: String, CaseIterable, Hashable, Sendable {
    case swift

    private static let languagesByExtension: [String: Self] = [
        "swift": .swift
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
        }
    }
}
