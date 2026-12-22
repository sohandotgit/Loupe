import AppKit
import DesignSystem
import DiffTextView
import Highlighting
import os

/// Colour and suggestions while typing.
///
/// Both stay off the main thread's critical path: colouring runs in the highlighter actor after each
/// change and lands a moment later, and suggestions come from an index built when the editor opened.
extension CodeTextView.Coordinator {
    private static let logger = Logger(subsystem: "com.sohanprakash.Pilcrow", category: "Editor")

    /// Colours the editor's text, replacing the colours of any earlier pass still on its way.
    func highlight(_ textView: NSTextView) {
        highlightTask?.cancel()
        guard let language = parent.language else { return }
        let text = textView.string
        let highlighter = parent.highlighter
        highlightTask = Task { [weak textView] in
            let spans: [SyntaxSpan]
            do {
                spans = try await highlighter.highlight(text, as: language)
            } catch {
                // The code stays readable in one colour, so note why and carry on.
                Self.logger.error("Couldn’t colour the editor: \(error.localizedDescription, privacy: .public)")
                return
            }
            guard !Task.isCancelled, let textView, textView.string == text else { return }
            Self.apply(spans, to: textView)
        }
    }

    /// Sets colours as attributes on the text; only colours change, so nothing is laid out again.
    private static func apply(_ spans: [SyntaxSpan], to textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let length = storage.length
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: Palette.text, range: NSRange(location: 0, length: length))
        for span in spans where span.range.lowerBound < length {
            let range = NSRange(
                location: span.range.lowerBound, length: min(span.range.upperBound, length) - span.range.lowerBound)
            storage.addAttribute(.foregroundColor, value: span.token.color, range: range)
        }
        storage.endEditing()
        // Text typed next starts plain, until the next pass colours it.
        textView.typingAttributes[.foregroundColor] = Palette.text
    }

    /// Shows the system's completion list once a name is two characters long, the caret is at its
    /// end, and the file has names that continue it.
    func suggestCompletions(in textView: NSTextView) {
        guard let textView = textView as? CodeTextView.SavingTextView, !textView.isCompleting,
            !textView.isInsertingCompletion, textView.hasMarkedText() == false
        else { return }
        let range = textView.rangeForUserCompletion
        guard range.location != NSNotFound, range.length >= CompletionIndex.minimumPrefixLength,
            !Self.continuesName(after: range.upperBound, in: textView.string as NSString)
        else { return }
        let prefix = (textView.string as NSString).substring(with: range)
        guard !completions(for: prefix, in: textView).isEmpty else { return }
        // After this change has settled, so the list opens on the text as it now is.
        DispatchQueue.main.async { [weak textView] in
            guard let textView, !textView.isCompleting, textView.window?.firstResponder === textView else { return }
            textView.complete(nil)
        }
    }

    func textView(
        _ textView: NSTextView, completions _: [String], forPartialWordRange charRange: NSRange,
        indexOfSelectedItem index: UnsafeMutablePointer<Int>?
    ) -> [String] {
        index?.pointee = 0
        let prefix = (textView.string as NSString).substring(with: charRange)
        let words = completions(for: prefix, in: textView)
        if words.isEmpty { (textView as? CodeTextView.SavingTextView)?.isCompleting = false }
        return words
    }

    /// Names come from the file and from the editor's text, leaving out the name being typed, so a
    /// half-typed word is never offered as a suggestion for itself.
    private func completions(for prefix: String, in textView: NSTextView) -> [String] {
        let index = parent.completions ?? CompletionIndex(text: "")
        let text = textView.string as NSString
        let name = Self.name(around: textView.selectedRange().location, in: text)
        return index.completions(for: prefix, alsoIn: text.replacingCharacters(in: name, with: " "))
    }

    /// Whether a name carries on past `location`, so the caret sits inside it rather than at its end.
    static func continuesName(after location: Int, in text: NSString) -> Bool {
        guard location < text.length, let scalar = Unicode.Scalar(text.character(at: location)) else {
            return false
        }
        return CompletionIndex.isIdentifier(scalar)
    }

    /// The whole name the caret at `location` touches, or an empty range there if none.
    static func name(around location: Int, in text: NSString) -> NSRange {
        func isName(_ index: Int) -> Bool {
            guard let scalar = Unicode.Scalar(text.character(at: index)) else { return false }
            return CompletionIndex.isIdentifier(scalar)
        }
        let location = min(max(location, 0), text.length)
        var start = location
        while start > 0, isName(start - 1) { start -= 1 }
        var end = location
        while end < text.length, isName(end) { end += 1 }
        return NSRange(location: start, length: end - start)
    }
}
