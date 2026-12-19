import AppKit
import CoreGraphics
import CoreText
import DesignSystem
import DiffModel

/// Draws a file's diff as two columns, old on the left and new on the right, sharing one row layout.
///
/// Only the rows inside the dirty rectangle are drawn, found by binary search in
/// ``SideBySideLayout``, so a file of any length scrolls at the same cost. Long lines soft-wrap,
/// and a row is as tall as its taller side, so both columns stay aligned.
final class SideBySideDiffView: NSView {
    private var metrics = DiffTextMetrics()
    private(set) var document: SideBySideDocument?
    private var diffLayout: SideBySideLayout?
    private lazy var textAttributes: [NSAttributedString.Key: Any] = [
        .font: metrics.font,
        NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ document: SideBySideDocument) {
        self.document = document
        diffLayout = nil
        let largestNumber = document.file.lines.reduce(0) { max($0, $1.oldNumber ?? 0, $1.newNumber ?? 0) }
        metrics.fitGutter(toDigits: String(largestNumber).count)
        setAccessibilityLabel("Changes to \(document.file.path)")
        needsDisplay = true
    }

    /// Sizes the view for a visible width, laying rows out again only when the column count changes.
    func fit(width: CGFloat, minimumHeight: CGFloat) {
        guard width > 0 else { return }
        let columns = metrics.columns(forViewWidth: width)
        if let document, diffLayout?.columns != columns {
            diffLayout = SideBySideLayout(
                document: document,
                columns: columns,
                metrics: .init(lineHeight: metrics.lineHeight, hunkHeaderHeight: metrics.hunkHeaderHeight))
            needsDisplay = true
        }
        let contentHeight = CGFloat(diffLayout?.totalHeight ?? 0) + metrics.lineHeight
        let size = NSSize(width: width, height: max(contentHeight, minimumHeight))
        if frame.size != size {
            setFrameSize(size)
            needsDisplay = true
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        Palette.surface.setFill()
        dirtyRect.fill()
        guard let document, let diffLayout, let context = NSGraphicsContext.current?.cgContext else { return }
        // Core Text draws upside down in a flipped view unless the text matrix flips it back.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let split = ((bounds.width - 1) / 2).rounded(.down)

        for row in diffLayout.rows(overlapping: Double(dirtyRect.minY), Double(dirtyRect.maxY)) {
            let rowRect = NSRect(
                x: 0, y: diffLayout.top(ofRow: row), width: bounds.width, height: diffLayout.height(ofRow: row))
            switch document.rows[row] {
            case .hunkHeader(let hunk):
                drawHunkHeader(document.file.hunks[hunk], isFirst: row == 0, in: rowRect, context: context)
            case .lines(let left, let right):
                let leftRect = NSRect(x: 0, y: rowRect.minY, width: split, height: rowRect.height)
                let rightRect = NSRect(
                    x: split + 1, y: rowRect.minY, width: bounds.width - split - 1, height: rowRect.height)
                drawSide(left, isOld: true, in: leftRect, document: document, context: context)
                drawSide(right, isOld: false, in: rightRect, document: document, context: context)
                Palette.separator.setFill()
                NSRect(x: split, y: rowRect.minY, width: 1, height: rowRect.height).fill()
            }
        }
    }

    private func drawHunkHeader(_ hunk: Hunk, isFirst: Bool, in rect: NSRect, context: CGContext) {
        Palette.well.setFill()
        rect.fill()
        if !isFirst {
            Palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
        }
        let baseline = rect.minY + ((rect.height - metrics.lineHeight) / 2).rounded() + metrics.baselineOffset
        let range = hunk.rangeDescription
        let x = metrics.gutterWidth + metrics.textInset
        drawText(range, at: CGPoint(x: x, y: baseline), color: Palette.tertiaryText, context: context)
        if !hunk.section.isEmpty {
            let sectionX = x + CGFloat(range.count + 2) * metrics.characterWidth
            context.saveGState()
            context.clip(
                to: NSRect(
                    x: sectionX, y: rect.minY, width: rect.maxX - sectionX - metrics.textInset, height: rect.height))
            drawText(
                hunk.section, at: CGPoint(x: sectionX, y: baseline), color: Palette.secondaryText, context: context)
            context.restoreGState()
        }
    }

    private func drawSide(
        _ index: Int?, isOld: Bool, in rect: NSRect, document: SideBySideDocument, context: CGContext
    ) {
        guard let index, let diffLayout else {
            // Nothing on this side: the line was added or removed on the other.
            Palette.well.setFill()
            rect.fill()
            return
        }
        let line = document.file.lines[index]
        let numberColor: NSColor
        switch line.kind {
        case .context:
            numberColor = Palette.tertiaryText
        case .addition:
            Palette.additionBackground.setFill()
            rect.fill()
            numberColor = Palette.addition
        case .deletion:
            Palette.deletionBackground.setFill()
            rect.fill()
            numberColor = Palette.deletion
        }

        let baseline = rect.minY + metrics.baselineOffset
        if let number = isOld ? line.oldNumber : line.newNumber {
            let label = String(number)
            let x =
                rect.minX + metrics.gutterWidth - metrics.gutterPadding - CGFloat(label.count) * metrics.characterWidth
            drawText(label, at: CGPoint(x: x, y: baseline), color: numberColor, context: context)
        }

        let textX = rect.minX + metrics.gutterWidth + metrics.textInset
        let text = document.displayText[index]
        context.saveGState()
        context.clip(to: NSRect(x: textX, y: rect.minY, width: rect.maxX - textX, height: rect.height))
        for (offset, segment) in LineWrapper.segments(of: text, columns: diffLayout.columns).enumerated() {
            let y = baseline + CGFloat(offset) * metrics.lineHeight
            drawText(String(text[segment]), at: CGPoint(x: textX, y: y), color: Palette.text, context: context)
        }
        context.restoreGState()
    }

    private func drawText(_ string: String, at point: CGPoint, color: NSColor, context: CGContext) {
        guard !string.isEmpty else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: textAttributes))
        context.setFillColor(color.cgColor)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}
