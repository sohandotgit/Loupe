import AppKit
import CoreText
import DesignSystem
import DiffModel
import Highlighting

/// Drawing code in its syntax colours.
extension SideBySideDiffView {
    /// The colours of line `index`, when they belong to the document on screen.
    func syntaxSpans(ofLine index: Int) -> [SyntaxSpan] {
        guard let highlights, let document, highlights.fileID == document.file.id,
            highlights.lines.count == document.file.lines.count
        else { return [] }
        return highlights.lines[index]
    }

    /// Draws one wrapped piece of a line, coloured by `spans`, which count columns from the line's start.
    func drawCode(
        _ text: String, segment: Range<String.Index>, spans: [SyntaxSpan], at point: CGPoint, context: CGContext
    ) {
        let piece = String(text[segment])
        guard !piece.isEmpty else { return }
        let string = NSMutableAttributedString(string: piece, attributes: textAttributes)
        let fromContext = NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String)
        let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let segmentStart = text.distance(from: text.startIndex, to: segment.lowerBound)
        let segmentLength = piece.count
        for span in spans {
            let lower = max(span.range.lowerBound - segmentStart, 0)
            let upper = min(span.range.upperBound - segmentStart, segmentLength)
            guard lower < upper else { continue }
            let start = piece.index(piece.startIndex, offsetBy: lower)
            let range = NSRange(start..<piece.index(start, offsetBy: upper - lower), in: piece)
            string.removeAttribute(fromContext, range: range)
            string.addAttribute(colorKey, value: span.token.color.cgColor, range: range)
        }
        let line = CTLineCreateWithAttributedString(string)
        context.setFillColor(Palette.text.cgColor)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}
