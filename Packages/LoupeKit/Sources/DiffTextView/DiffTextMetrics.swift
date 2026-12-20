import AppKit

/// Font and spacing for the diff, measured once.
///
/// The font is monospaced, so a column is one character wide and wrapping is arithmetic.
struct DiffTextMetrics {
    let font: NSFont
    let characterWidth: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let lineHeight: CGFloat
    let hunkHeaderHeight: CGFloat
    /// Width of the line-number column on each side, sized for the longest number in the file.
    private(set) var gutterWidth: CGFloat
    /// Space between the gutter and the text, and after the text.
    let textInset: CGFloat

    init(fontSize: CGFloat = 12) {
        font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        characterWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        ascent = font.ascender
        descent = -font.descender
        lineHeight = (fontSize * 1.75).rounded()
        hunkHeaderHeight = (fontSize * 2.5).rounded()
        gutterWidth = 0
        textInset = 10
        fitGutter(toDigits: 3)
    }

    /// Space between a line number and the text column.
    var gutterPadding: CGFloat { 8 }

    /// Room at the gutter's leading edge for the ask button that appears on hover.
    var buttonLane: CGFloat { 24 }

    /// Side of the square ask button.
    var buttonSize: CGFloat { 16 }

    /// Widens or narrows the gutter so `digits`-digit line numbers fit after the button lane.
    mutating func fitGutter(toDigits digits: Int) {
        gutterWidth = (buttonLane + characterWidth * CGFloat(max(digits, 3)) + gutterPadding).rounded(.up)
    }

    /// Where text sits in a line of ``lineHeight``: centred on its glyph height.
    var baselineOffset: CGFloat {
        ((lineHeight - ascent - descent) / 2 + ascent).rounded()
    }

    /// Characters that fit in one side's text area for a view of `width`.
    func columns(forViewWidth width: CGFloat) -> Int {
        let side = (width - 1) / 2
        let text = side - gutterWidth - textInset * 2
        return max(Int(text / characterWidth), 8)
    }
}
