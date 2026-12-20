import DesignSystem
import DiffModel
import SwiftUI

/// What floats next to the selection in the diff: the action bar over selected text, or the ask box.
public struct SelectionComposer: View {
    private let review: ReviewModel
    private let document: SideBySideDocument

    public init(review: ReviewModel, document: SideBySideDocument) {
        self.review = review
        self.document = document
    }

    public var body: some View {
        Group {
            // While editing, the editor covers the window and nothing floats in the diff.
            if review.editing == nil, let selection = review.selection, let anchor = document.anchor(for: selection) {
                let editable = document.editableLines(for: selection)
                if review.isComposing {
                    AskBox(review: review, anchor: anchor, editable: editable)
                } else {
                    SelectionActionBar(review: review, anchor: anchor, editable: editable)
                }
            }
        }
        // The composer is hosted inside the diff, outside the window's SwiftUI hierarchy.
        .tint(Color(nsColor: Palette.accent))
    }
}

/// The Edit button: rewrite the selected lines by hand.
struct EditLinesButton: View {
    let review: ReviewModel
    let editable: EditableLines?

    var body: some View {
        Button("Edit") {
            if let editable { review.edit(editable) }
        }
        .disabled(editable == nil)
        .help(editable == nil ? "Pick lines on the new side to edit them" : "Edit these lines yourself")
    }
}

/// A box under the selection for a question, or for a change the agent should make.
///
/// Both actions are always there; the one the box was opened for is the prominent button and what
/// Return sends. Command-Return always asks for a change.
struct AskBox: View {
    /// Glass tinted with the card's surface, so code scrolling underneath doesn't show through the words.
    static let glass = Glass.regular.tint(Color(nsColor: Palette.surface).opacity(0.85))

    @Bindable var review: ReviewModel
    let anchor: DiffAnchor
    let editable: EditableLines?
    @FocusState private var isFocused: Bool

    private var hasText: Bool { !review.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var isChange: Bool { review.intent == .change }

    private var placeholder: String {
        let lines = anchor.lineDescription.lowercased()
        return isChange ? "Describe a change to \(lines)" : "Ask about \(lines)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            TextField(placeholder, text: $review.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...8)
                .focused($isFocused)
                .onSubmit(isChange ? change : ask)
                .padding(.horizontal, Spacing.xSmall)
                .padding(.top, Spacing.xSmall)
            HStack(spacing: Spacing.small) {
                EditLinesButton(review: review, editable: editable)
                    .buttonStyle(.borderless)
                Spacer()
                Text(review.agentName)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                if isChange {
                    Button("Ask", action: ask)
                        .disabled(!hasText)
                    changeButton
                        .buttonStyle(.glassProminent)
                } else {
                    changeButton
                    Button("Ask", action: ask)
                        .buttonStyle(.glassProminent)
                        .disabled(!hasText)
                }
            }
            .controlSize(.small)
        }
        .padding(Spacing.small + 2)
        .frame(width: 400)
        .glassEffect(Self.glass, in: .rect(cornerRadius: 14))
        .onAppear { isFocused = true }
        .onExitCommand { review.clearSelection() }
    }

    private var changeButton: some View {
        Button("Change", action: change)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!hasText || !review.canChange)
            .help(
                review.canChange
                    ? "Have \(review.agentName) edit the code, then review its change (⌘↩)"
                    : "Commit, keep or reject the open change first")
    }

    private func ask() {
        guard hasText else { return }
        review.ask(review.draft, about: anchor)
    }

    private func change() {
        guard hasText, review.canChange else { return }
        review.change(review.draft, about: anchor)
    }
}

/// A small bar over selected text: ask about it, change it, edit it by hand, or have it explained.
struct SelectionActionBar: View {
    let review: ReviewModel
    let anchor: DiffAnchor
    let editable: EditableLines?

    var body: some View {
        HStack(spacing: 0) {
            Button("Ask") { review.compose(.ask) }
                .help("Ask \(review.agentName) about the selection")
            Button("Change") { review.compose(.change) }
                .disabled(!review.canChange)
                .help(
                    review.canChange
                        ? "Have \(review.agentName) change the selection"
                        : "Commit, keep or reject the open change first")
            EditLinesButton(review: review, editable: editable)
            Button("Explain") { review.explain(anchor) }
                .help("Have \(review.agentName) explain the selection")
        }
        .buttonStyle(.accessoryBar)
        .controlSize(.small)
        .padding(3)
        .glassEffect(AskBox.glass, in: .capsule)
    }
}
