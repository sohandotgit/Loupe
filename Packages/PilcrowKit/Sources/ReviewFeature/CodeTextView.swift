import AppKit
import DesignSystem
import Highlighting
import SwiftUI

/// A code editor, numbered with the file's own line numbers.
///
/// It's monospaced, with undo and none of the smart substitutions that suit prose. Return keeps the
/// line's indentation. Code is coloured as it's typed, and names from the file are suggested in the
/// system's completion list; see the assistance extension.
struct CodeTextView: NSViewRepresentable {
    static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    static let lineHeight = (font.ascender - font.descender + font.leading).rounded(.up)

    @Binding var text: String
    /// The file's number for the first line, so the gutter matches the diff.
    let firstLineNumber: Int
    /// UTF-16 offsets to select when the editor opens; the caret goes to the end when there are none.
    let initialSelection: Range<Int>?
    /// The code's language, for colour and keywords; `nil` leaves it plain.
    let language: SyntaxLanguage?
    let highlighter: any SyntaxHighlighting
    /// Words to suggest, once they're read from the file.
    let completions: CompletionIndex?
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
        context.coordinator.highlight(textView)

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
        context.coordinator.highlight(textView)
    }

    /// Saves on ⌘S itself, since the editor isn't a document window.
    final class SavingTextView: NSTextView {
        var onSave: () -> Void = {}
        /// Whether the system's completion list is showing.
        var isCompleting = false
        /// Set while a chosen name goes in, so that change doesn't open the list again.
        var isInsertingCompletion = false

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

        /// Completes whole names, including underscores and `$`, not just the letters of a word.
        override var rangeForUserCompletion: NSRange {
            let caret = selectedRange()
            guard caret.length == 0 else { return NSRange(location: NSNotFound, length: 0) }
            let text = string as NSString
            var start = caret.location
            while start > 0, let scalar = Unicode.Scalar(text.character(at: start - 1)),
                CompletionIndex.isIdentifier(scalar)
            {
                start -= 1
            }
            guard start < caret.location else { return NSRange(location: NSNotFound, length: 0) }
            return NSRange(location: start, length: caret.location - start)
        }

        override func complete(_ sender: Any?) {
            isCompleting = true
            super.complete(sender)
        }

        /// Puts a name in only once it's chosen with Return or Tab, never while moving through the list
        /// or as a side effect of typing on, so code never changes by surprise.
        override func insertCompletion(
            _ word: String, forPartialWordRange charRange: NSRange, movement: Int, isFinal flag: Bool
        ) {
            guard flag else { return }
            isCompleting = false
            guard movement == NSTextMovement.return.rawValue || movement == NSTextMovement.tab.rawValue else {
                return
            }
            isInsertingCompletion = true
            defer { isInsertingCompletion = false }
            super.insertCompletion(word, forPartialWordRange: charRange, movement: movement, isFinal: flag)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeTextView
        weak var ruler: LineNumberRuler?
        var highlightTask: Task<Void, Never>?

        init(_ parent: CodeTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            ruler?.textDidChange()
            highlight(textView)
            suggestCompletions(in: textView)
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.cancelOperation(_:)), #selector(NSTextView.complete(_:)):
                // Escape closes the completion list when it's up; otherwise it closes the editor.
                if (textView as? SavingTextView)?.isCompleting == true { return false }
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
