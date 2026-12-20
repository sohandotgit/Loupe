import AppKit
import DesignSystem
import DiffModel
import SwiftUI

/// An editor under the selected lines, for rewriting them by hand.
///
/// Saving writes straight to the file in the working tree, and the diff is read again.
struct LineEditor: View {
    /// Lines shown before the editor scrolls.
    static let visibleLineRange = 3...16
    static let lineHeight: CGFloat = 16

    @Bindable var review: ReviewModel
    let lines: EditableLines

    private var isUnchanged: Bool { review.editText == lines.text }

    private var editorHeight: CGFloat {
        let count = review.editText.count { $0 == "\n" } + 1
        let visible = min(max(count, Self.visibleLineRange.lowerBound), Self.visibleLineRange.upperBound)
        return CGFloat(visible) * Self.lineHeight + 12
    }

    private func save() {
        guard !isUnchanged else { return }
        review.saveEdit()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Editing \(lines.lineDescription.lowercased()) of \(lines.path)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
                .padding(.horizontal, Spacing.xSmall)
            CodeTextView(text: $review.editText, onSave: save, onCancel: review.stopEditing)
                .frame(height: editorHeight)
                .background(Color(nsColor: Palette.well), in: .rect(cornerRadius: 8))
                .accessibilityLabel("Code")
            if let error = review.editError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color(nsColor: Palette.deletion))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Spacing.small) {
                if review.isSavingEdit {
                    ProgressView()
                        .controlSize(.mini)
                }
                Spacer()
                Button("Cancel", action: review.stopEditing)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut("s")
                    .disabled(isUnchanged || review.isSavingEdit)
                    .help("Write these lines to the file (⌘S)")
            }
            .controlSize(.small)
        }
        .padding(Spacing.small + 2)
        // As wide as the code allows: the diff narrows it to fit the new side.
        .frame(minWidth: 320, idealWidth: 560, maxWidth: 560)
        .glassEffect(AskBox.glass, in: .rect(cornerRadius: 14))
    }
}

/// A plain-text code editor: monospaced, with undo, and none of the smart substitutions that suit prose.
struct CodeTextView: NSViewRepresentable {
    @Binding var text: String
    let onSave: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        let textView = SavingTextView(usingTextLayoutManager: true)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.onSave = { [coordinator = context.coordinator] in coordinator.parent.onSave() }
        scrollView.documentView = textView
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
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = Palette.text
        textView.insertionPointColor = Palette.accent
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.string = text
        textView.delegate = context.coordinator
        // Focus the editor once it's in the window, with the caret at the end of the lines.
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
            textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
    }

    /// Saves on ⌘S itself, since the editor sits inside the diff rather than a document window.
    final class SavingTextView: NSTextView {
        var onSave: () -> Void = {}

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

        init(_ parent: CodeTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }

        func textView(_: NSTextView, doCommandBy selector: Selector) -> Bool {
            // Escape would offer word completions; here it closes the editor, like the ask box.
            guard
                selector == #selector(NSResponder.cancelOperation(_:)) || selector == #selector(NSTextView.complete(_:))
            else { return false }
            parent.onCancel()
            return true
        }
    }
}
