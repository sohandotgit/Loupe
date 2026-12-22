import AppKit
import DesignSystem
import Highlighting

extension SyntaxToken {
    /// The colour code of this kind is drawn in.
    public var color: NSColor {
        switch self {
        case .keyword: Palette.syntaxKeyword
        case .string: Palette.syntaxString
        case .comment: Palette.syntaxComment
        case .constant: Palette.syntaxConstant
        case .type: Palette.syntaxType
        case .function: Palette.syntaxFunction
        case .attribute: Palette.syntaxAttribute
        }
    }
}
