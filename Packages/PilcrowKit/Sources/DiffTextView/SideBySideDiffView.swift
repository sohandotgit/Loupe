import AppKit
import CoreGraphics
import CoreText
import DesignSystem
import DiffModel
import Highlighting

/// Draws a file's diff as two columns, old on the left and new on the right, sharing one row layout.
///
/// Only the rows inside the dirty rectangle are drawn, found by binary search in
/// ``SideBySideLayout``, so a file of any length scrolls at the same cost. Long lines soft-wrap,
/// and a row is as tall as its taller side, so both columns stay aligned.
///
/// The reviewer selects whole lines by dragging in the gutter, or text by dragging over it; see
/// the selection extension. A view supplied by the feature, such as the ask box, floats next to
/// the selection as a subview, so it scrolls with the lines it belongs to.
final class SideBySideDiffView: NSView {
    var metrics = DiffTextMetrics()
    private(set) var document: SideBySideDocument?
    private(set) var diffLayout: SideBySideLayout?
    lazy var textAttributes: [NSAttributedString.Key: Any] = [
        .font: metrics.font,
        NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ]

    /// The document's syntax colours, once they're ready; until then the code is drawn in one colour.
    var highlights: DiffHighlights? {
        didSet {
            if highlights != oldValue { needsDisplay = true }
        }
    }

    /// What's selected, drawn with the system's selection colour.
    var selection: DiffSelection? {
        didSet {
            guard selection != oldValue else { return }
            needsDisplay = true
            needsLayout = true
        }
    }
    /// Whether the pointer is still dragging out ``selection``.
    var isDragging = false {
        didSet { if isDragging != oldValue { needsDisplay = true } }
    }
    /// Called when the reviewer changes the selection, with whether they are still dragging.
    var onSelectionChange: ((DiffSelection?, Bool) -> Void)?
    /// The line under the pointer, which shows the ask button in its gutter.
    var hoveredLine: (row: Int, side: DiffSide)?
    var trackingArea: NSTrackingArea?
    /// The feature's view shown next to the selection, and where.
    var accessory: NSView?
    var accessoryPlacement = DiffAccessoryPlacement.belowSelection
    /// The selection whose accessory was last scrolled into view, so it's done once per selection.
    var revealedAccessorySelection: DiffSelection?
    var keyWindowObservers: [NSObjectProtocol] = []

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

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
        if self.document?.file.id != document.file.id {
            // Line indices belong to one file; the feature clears its own copy when the file changes.
            selection = nil
            hoveredLine = nil
        }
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
            needsLayout = true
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

    // MARK: Geometry

    /// Where the right column starts; the one-point separator sits just before it.
    var split: CGFloat { ((bounds.width - 1) / 2).rounded(.down) }

    func minX(of side: DiffSide) -> CGFloat { side == .old ? 0 : split + 1 }

    func width(of side: DiffSide) -> CGFloat { side == .old ? split : bounds.width - split - 1 }

    /// Where text starts on `side`, after the gutter.
    func textMinX(of side: DiffSide) -> CGFloat { minX(of: side) + metrics.gutterWidth + metrics.textInset }

    func rowRect(_ row: Int, side: DiffSide) -> NSRect {
        guard let diffLayout else { return .zero }
        return NSRect(
            x: minX(of: side), y: diffLayout.top(ofRow: row), width: width(of: side),
            height: diffLayout.height(ofRow: row))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        Palette.surface.setFill()
        dirtyRect.fill()
        guard let document, let diffLayout, let context = NSGraphicsContext.current?.cgContext else { return }
        // Core Text draws upside down in a flipped view unless the text matrix flips it back.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let selectedRows = selectedRowRange()

        for row in diffLayout.rows(overlapping: Double(dirtyRect.minY), Double(dirtyRect.maxY)) {
            switch document.rows[row] {
            case .hunkHeader(let hunk):
                let rect = NSRect(
                    x: 0, y: diffLayout.top(ofRow: row), width: bounds.width, height: diffLayout.height(ofRow: row))
                drawHunkHeader(document.file.hunks[hunk], isFirst: row == 0, in: rect, context: context)
            case .lines(let left, let right):
                for (index, side) in [(left, DiffSide.old), (right, DiffSide.new)] {
                    let isLineSelected = selection?.side == side && selectedRows?.contains(row) == true
                    drawSide(index, side: side, row: row, isLineSelected: isLineSelected, context: context)
                }
                Palette.separator.setFill()
                NSRect(x: split, y: diffLayout.top(ofRow: row), width: 1, height: diffLayout.height(ofRow: row)).fill()
            }
        }
        drawSelectionOutline(rows: selectedRows)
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

    private func drawSide(_ index: Int?, side: DiffSide, row: Int, isLineSelected: Bool, context: CGContext) {
        let rect = rowRect(row, side: side)
        guard let index, let document, let diffLayout else {
            // Nothing on this side: the line was added or removed on the other.
            Palette.well.setFill()
            rect.fill()
            if isLineSelected { fillLineSelection(rect) }
            return
        }
        let line = document.file.lines[index]
        var numberColor: NSColor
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
        if isLineSelected {
            fillLineSelection(rect)
            numberColor = .controlAccentColor
        }

        if let number = line.number(on: side) { drawNumber(number, color: numberColor, in: rect, context: context) }
        if !isDragging, let hoveredLine, hoveredLine.row == row, hoveredLine.side == side {
            drawAskButton(in: rect)
        }
        drawLineText(index, side: side, in: rect, columns: diffLayout.columns, context: context)
    }

    private func drawNumber(_ number: Int, color: NSColor, in rect: NSRect, context: CGContext) {
        let label = String(number)
        let x = rect.minX + metrics.gutterWidth - metrics.gutterPadding - CGFloat(label.count) * metrics.characterWidth
        drawText(label, at: CGPoint(x: x, y: rect.minY + metrics.baselineOffset), color: color, context: context)
    }

    private func drawLineText(_ index: Int, side: DiffSide, in rect: NSRect, columns: Int, context: CGContext) {
        guard let document else { return }
        let textX = rect.minX + metrics.gutterWidth + metrics.textInset
        let text = document.displayText[index]
        if selection?.granularity == .text, selection?.side == side {
            drawTextSelection(line: index, text: text, textX: textX, top: rect.minY)
        }
        context.saveGState()
        context.clip(to: NSRect(x: textX, y: rect.minY, width: rect.maxX - textX, height: rect.height))
        let spans = syntaxSpans(ofLine: index)
        for (offset, segment) in LineWrapper.segments(of: text, columns: columns).enumerated() {
            let y = rect.minY + metrics.baselineOffset + CGFloat(offset) * metrics.lineHeight
            if spans.isEmpty {
                drawText(String(text[segment]), at: CGPoint(x: textX, y: y), color: Palette.text, context: context)
            } else {
                drawCode(text, segment: segment, spans: spans, at: CGPoint(x: textX, y: y), context: context)
            }
        }
        context.restoreGState()
    }

    /// A small rounded button with a plus, in the gutter's leading lane of the hovered line.
    private func drawAskButton(in rowRect: NSRect) {
        let size = metrics.buttonSize
        let frame = NSRect(
            x: rowRect.minX + ((metrics.buttonLane - size) / 2).rounded(),
            y: rowRect.minY + ((metrics.lineHeight - size) / 2).rounded(), width: size, height: size)
        Palette.accent.setFill()
        NSBezierPath(roundedRect: frame, xRadius: 4.5, yRadius: 4.5).fill()
        let plus = NSBezierPath()
        let inset: CGFloat = 4.5
        plus.move(to: NSPoint(x: frame.midX, y: frame.minY + inset))
        plus.line(to: NSPoint(x: frame.midX, y: frame.maxY - inset))
        plus.move(to: NSPoint(x: frame.minX + inset, y: frame.midY))
        plus.line(to: NSPoint(x: frame.maxX - inset, y: frame.midY))
        plus.lineWidth = 1.5
        plus.lineCapStyle = .round
        Palette.surface.setStroke()
        plus.stroke()
    }

    func drawText(_ string: String, at point: CGPoint, color: NSColor, context: CGContext) {
        guard !string.isEmpty else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: textAttributes))
        context.setFillColor(color.cgColor)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}

/// Where the feature's view sits relative to the selection.
public enum DiffAccessoryPlacement: Hashable, Sendable {
    /// Under the last selected line, such as the ask box.
    case belowSelection
    /// Above where the selection starts, such as the small action bar for selected text.
    case aboveSelection
}
