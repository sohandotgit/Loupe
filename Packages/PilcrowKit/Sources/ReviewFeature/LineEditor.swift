import AppKit
import DesignSystem
import DiffModel
import Highlighting
import SwiftUI

/// The editor for rewriting lines by hand: a large card over the window, with everything behind it blurred.
///
/// It opens holding the lines the reviewer picked, with any characters they selected still selected,
/// so they can type straight over them. Saving writes to the file in the working tree, and the diff
/// is read again.
public struct LineEditorOverlay: View {
    @Bindable private var review: ReviewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(review: ReviewModel) {
        self.review = review
    }

    public var body: some View {
        ZStack {
            if let lines = review.editing {
                BlurredBackdrop()
                    // Clicks behind the editor go nowhere, so a stray one can't drop the edit.
                    .contentShape(.rect)
                    .onTapGesture {}
                    .transition(.opacity)
                LineEditor(review: review, lines: lines)
                    .padding(.horizontal, 64)
                    .padding(.vertical, 48)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: review.editing)
        .tint(Color(nsColor: Palette.accent))
    }
}

/// The window's content blurred and dimmed, behind the editor.
private struct BlurredBackdrop: View {
    var body: some View {
        WithinWindowBlur()
            .overlay(Color(nsColor: Palette.ground).opacity(0.15))
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// A system material that blurs the views behind it in the same window.
private struct WithinWindowBlur: NSViewRepresentable {
    func makeNSView(context _: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .withinWindow
        view.material = .fullScreenUI
        view.state = .active
        return view
    }

    func updateNSView(_: NSVisualEffectView, context _: Context) {}
}

/// The editor card: which file and lines, the code, and Cancel and Save.
struct LineEditor: View {
    static let maxSize = CGSize(width: 980, height: 760)
    /// Rows of room the editor keeps below the code to write more, and the fewest it ever shows.
    static let spareRows = 6
    static let minimumRows = 14
    /// Room for the header, footer and the code's insets.
    static let chromeHeight: CGFloat = 44 + 52 + 26

    /// As tall as the code plus room to grow, so one line doesn't open a page of empty space.
    private var height: CGFloat {
        let lineCount = review.editText.utf8.count { $0 == UInt8(ascii: "\n") } + 1
        let rows = max(lineCount + Self.spareRows, Self.minimumRows)
        return min(CGFloat(rows) * CodeTextView.lineHeight + Self.chromeHeight, Self.maxSize.height)
    }

    @Bindable var review: ReviewModel
    let lines: EditableLines

    private var isUnchanged: Bool { review.editText == lines.text }

    private var fileName: String { lines.path.split(separator: "/").last.map(String.init) ?? lines.path }

    private var directory: String {
        guard let slash = lines.path.lastIndex(of: "/") else { return "" }
        return String(lines.path[..<slash])
    }

    private func save() {
        guard !isUnchanged else { return }
        review.saveEdit()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            CodeTextView(
                text: $review.editText, firstLineNumber: lines.lineNumbers.lowerBound,
                initialSelection: lines.selectedRange, language: SyntaxLanguage(path: lines.path),
                highlighter: review.highlighter, completions: review.editCompletions, onSave: save,
                onCancel: review.stopEditing
            )
            .accessibilityLabel("Code")
            Divider()
            footer
        }
        .frame(maxWidth: Self.maxSize.width, maxHeight: height)
        .background(Color(nsColor: Palette.surface))
        .clipShape(.rect(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color(nsColor: Palette.separator))
        }
        .shadow(color: .black.opacity(0.22), radius: 28, y: 14)
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: "pencil")
                .foregroundStyle(.secondary)
            Text(fileName)
                .fontWeight(.medium)
            Text(directory)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: Spacing.small)
            Text(lines.lineDescription)
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, Spacing.large)
        .frame(height: 44)
    }

    private var footer: some View {
        HStack(spacing: Spacing.small) {
            if let error = review.editError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: Palette.deletion))
                    .lineLimit(2)
            } else {
                Text("Saving writes these lines to the file.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: Spacing.small)
            if review.isSavingEdit {
                ProgressView()
                    .controlSize(.small)
            }
            Button("Cancel", action: review.stopEditing)
                .keyboardShortcut(.cancelAction)
            Button("Save", action: save)
                .buttonStyle(.glassProminent)
                .keyboardShortcut("s")
                .disabled(isUnchanged || review.isSavingEdit)
                .help("Write these lines to the file (⌘S)")
        }
        .padding(.horizontal, Spacing.large)
        .frame(height: 52)
    }
}
