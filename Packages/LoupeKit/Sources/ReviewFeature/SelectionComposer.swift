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
        if let selection = review.selection, let anchor = document.anchor(for: selection) {
            Group {
                if review.isComposing {
                    AskBox(review: review, anchor: anchor)
                } else {
                    SelectionActionBar(review: review, anchor: anchor)
                }
            }
            // The composer is hosted inside the diff, outside the window's SwiftUI hierarchy.
            .tint(Color(nsColor: Palette.accent))
        }
    }
}

/// A box under the selected lines for a question.
struct AskBox: View {
    /// Glass tinted with the card's surface, so code scrolling underneath doesn't show through the words.
    static let glass = Glass.regular.tint(Color(nsColor: Palette.surface).opacity(0.85))

    @Bindable var review: ReviewModel
    let anchor: DiffAnchor
    @FocusState private var isFocused: Bool

    private var canAsk: Bool { !review.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            TextField(
                "Ask about \(anchor.lineDescription.lowercased())", text: $review.draft, axis: .vertical
            )
            .textFieldStyle(.plain)
            .lineLimit(1...8)
            .focused($isFocused)
            .onSubmit(ask)
            .padding(.horizontal, Spacing.xSmall)
            .padding(.top, Spacing.xSmall)
            HStack(spacing: Spacing.small) {
                Text(review.agentName)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Change") {}
                    .disabled(true)
                    .help("Asking an agent to change code comes in the next update")
                Button("Ask", action: ask)
                    .buttonStyle(.glassProminent)
                    .disabled(!canAsk)
            }
            .controlSize(.small)
        }
        .padding(Spacing.small + 2)
        .frame(width: 400)
        .glassEffect(Self.glass, in: .rect(cornerRadius: 14))
        .onAppear { isFocused = true }
        .onExitCommand { review.clearSelection() }
    }

    private func ask() {
        guard canAsk else { return }
        review.ask(review.draft, about: anchor)
    }
}

/// A small bar over selected text: ask about it, or have it explained.
struct SelectionActionBar: View {
    let review: ReviewModel
    let anchor: DiffAnchor

    var body: some View {
        HStack(spacing: 0) {
            Button("Ask") { review.compose() }
                .help("Ask \(review.agentName) about the selection")
            Button("Change") {}
                .disabled(true)
                .help("Asking an agent to change code comes in the next update")
            Button("Explain") { review.explain(anchor) }
                .help("Have \(review.agentName) explain the selection")
        }
        .buttonStyle(.accessoryBar)
        .controlSize(.small)
        .padding(3)
        .glassEffect(AskBox.glass, in: .capsule)
    }
}
