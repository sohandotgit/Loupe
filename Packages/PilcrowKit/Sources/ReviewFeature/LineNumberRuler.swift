import AppKit
import DesignSystem

/// The editor's gutter: each line's number in the file, beside the first row it wraps onto.
final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?
    private let firstLineNumber: Int
    private let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        .foregroundColor: Palette.tertiaryText,
    ]

    init(textView: NSTextView, firstLineNumber: Int) {
        self.textView = textView
        self.firstLineNumber = firstLineNumber
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        updateThickness()
        // Scrolling moves the lines under the numbers.
        if let clipView = scrollView?.contentView {
            clipView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(clipViewDidScroll), name: NSView.boundsDidChangeNotification, object: clipView
            )
        }
    }

    @objc private func clipViewDidScroll(_: Notification) {
        needsDisplay = true
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool { true }

    /// Redraws the numbers after an edit, widening the gutter if a number has grown a digit.
    func textDidChange() {
        updateThickness()
        needsDisplay = true
    }

    /// Wide enough for the largest number, so the code doesn't shift as lines are added.
    private func updateThickness() {
        let lineCount = (textView?.string.utf8.count { $0 == UInt8(ascii: "\n") } ?? 0) + 1
        let digits = max(String(firstLineNumber + lineCount - 1).count, 3)
        let thickness = CGFloat(digits) * 7 + 24
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    override func draw(_ dirtyRect: NSRect) {
        // No background or edge: the numbers sit on the card like the diff's.
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in _: NSRect) {
        guard let textView, let layoutManager = textView.textLayoutManager,
            let contentManager = layoutManager.textContentManager
        else { return }
        let visible = textView.visibleRect
        let origin = textView.textContainerOrigin
        let text = textView.string as NSString
        var number = firstLineNumber
        var lastParagraphStart = -1
        let documentStart = layoutManager.documentRange.location
        layoutManager.enumerateTextLayoutFragments(from: documentStart, options: [.ensuresLayout]) { fragment in
            let frame = fragment.layoutFragmentFrame
            if frame.minY + origin.y > visible.maxY { return false }
            let start = contentManager.offset(from: documentStart, to: fragment.rangeInElement.location)
            // Count the lines between paragraphs, in case a fragment holds more than one.
            if lastParagraphStart >= 0 {
                let between = NSRange(location: lastParagraphStart, length: start - lastParagraphStart)
                number += text.substring(with: between).utf16.count { $0 == 10 }
            }
            lastParagraphStart = start
            if frame.maxY + origin.y >= visible.minY {
                let label = String(number) as NSString
                let size = label.size(withAttributes: attributes)
                let firstLineHeight = fragment.textLineFragments.first?.typographicBounds.height ?? frame.height
                let top = convert(NSPoint(x: 0, y: frame.minY + origin.y), from: textView).y
                label.draw(
                    at: NSPoint(x: ruleThickness - size.width - 10, y: top + (firstLineHeight - size.height) / 2),
                    withAttributes: attributes)
            }
            return true
        }
    }
}
