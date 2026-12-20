import AppKit
import DesignSystem
import SwiftUI

/// A plain-text code editor, numbered with the file's own line numbers.
///
/// It's monospaced, with undo and none of the smart substitutions that suit prose. Return keeps the
/// line's indentation.
struct CodeTextView: NSViewRepresentable {
    static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    static let lineHeight = (font.ascender - font.descender + font.leading).rounded(.up)

    @Binding var text: String
    /// The file's number for the first line, so the gutter matches the diff.
    let firstLineNumber: Int
    /// UTF-16 offsets to select when the editor opens; the caret goes to the end when there are none.
    let initialSelection: Range<Int>?
    let onSave: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        let textView = SavingTextView.makeCodeView()
        textView.onSave = { [coordinator = context.coordinator] in coordinator.parent.onSave() }
        scrollView.documentView = textView
        textView.string = text
        textView.delegate = context.coordinator

        let ruler = LineNumberRuler(textView: textView, firstLineNumber: firstLineNumber)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        context.coordinator.ruler = ruler

        // Focus the editor once it's in the window, with the picked characters selected.
        let length = (textView.string as NSString).length
        let selection =
            initialSelection.map { range in
                let start = min(range.lowerBound, length)
                return NSRange(location: start, length: min(range.upperBound, length) - start)
            } ?? NSRange(location: length, length: 0)
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
            textView.setSelectedRange(selection)
            textView.scrollRangeToVisible(selection)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
        context.coordinator.ruler?.textDidChange()
    }

    /// Saves on ⌘S itself, since the editor isn't a document window.
    final class SavingTextView: NSTextView {
        var onSave: () -> Void = {}

        /// A text view set up for code: monospaced, wrapping to its width, with undo and Find.
        static func makeCodeView() -> SavingTextView {
            let textView = SavingTextView(usingTextLayoutManager: true)
            textView.autoresizingMask = [.width]
            textView.isVerticallyResizable = true
            textView.isHorizontallyResizable = false
            textView.minSize = .zero
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = true
            textView.isRichText = false
            textView.importsGraphics = false
            textView.allowsUndo = true
            textView.usesFindBar = true
            textView.isAutomaticQuoteSubstitutionEnabled = false
            textView.isAutomaticDashSubstitutionEnabled = false
            textView.isAutomaticTextReplacementEnabled = false
            textView.isAutomaticSpellingCorrectionEnabled = false
            textView.isContinuousSpellCheckingEnabled = false
            textView.isAutomaticLinkDetectionEnabled = false
            textView.font = CodeTextView.font
            textView.textColor = Palette.text
            textView.insertionPointColor = Palette.accent
            textView.drawsBackground = false
            textView.textContainerInset = NSSize(width: 6, height: 12)
            return textView
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers == .command, event.charactersIgnoringModifiers == "s" {
                onSave()
                return true
            }
            return super.performKeyEquivalent(with: event)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeTextView
        weak var ruler: LineNumberRuler?

        init(_ parent: CodeTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            ruler?.textDidChange()
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.cancelOperation(_:)), #selector(NSTextView.complete(_:)):
                // Escape would offer word completions; here it closes the editor.
                parent.onCancel()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                textView.insertText(
                    "\n" + Self.indentation(before: textView.selectedRange(), in: textView.string),
                    replacementRange: textView.selectedRange())
                return true
            default:
                return false
            }
        }

        /// The leading spaces and tabs of the line where `range` starts.
        static func indentation(before range: NSRange, in text: String) -> String {
            let string = text as NSString
            let line = string.lineRange(for: NSRange(location: range.location, length: 0))
            let head = string.substring(with: NSRange(location: line.location, length: range.location - line.location))
            return String(head.prefix { $0 == " " || $0 == "\t" })
        }
    }
}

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
