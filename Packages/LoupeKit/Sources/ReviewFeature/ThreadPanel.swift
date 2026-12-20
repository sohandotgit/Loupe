import DesignSystem
import DiffModel
import Foundation
import SwiftUI

/// The right side: questions about the diff and the agent's answers, newest at the bottom.
public struct ThreadPanel: View {
    private let review: ReviewModel
    private let reveal: (DiffAnchor) -> Void
    private let showFile: (String) -> Void

    /// - Parameters:
    ///   - reveal: Shows a thread's lines in the diff.
    ///   - showFile: Shows a file's diff, by path.
    public init(
        review: ReviewModel, reveal: @escaping (DiffAnchor) -> Void, showFile: @escaping (String) -> Void
    ) {
        self.review = review
        self.reveal = reveal
        self.showFile = showFile
    }

    public var body: some View {
        if review.threads.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("No Thread Yet")
                } icon: {
                    // The sun: the agent is ready. It becomes an eclipse while the agent works.
                    AgentStatusGlyph(.ready)
                        .frame(width: 32, height: 32)
                }
            } description: {
                Text(
                    "Drag in the gutter to pick lines, or select text, then ask \(review.agentName) about it, "
                        + "have it make a change, or edit it yourself.")
            }
        } else {
            ScrollView {
                LazyVStack(spacing: Spacing.medium) {
                    ForEach(review.threads) { thread in
                        ThreadCard(
                            thread: thread, review: review, reveal: reveal, showFile: showFile,
                            close: { review.close(thread) })
                    }
                }
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.xSmall)
            }
            .defaultScrollAnchor(.bottom)
            // The toolbar has no background, so answers stop at its edge instead of running under its buttons.
            .clipShape(.rect)
        }
    }
}

/// One thread: the lines it's about, each question with its answer, and a follow-up field.
struct ThreadCard: View {
    let thread: ReviewThread
    let review: ReviewModel
    let reveal: (DiffAnchor) -> Void
    let showFile: (String) -> Void
    let close: () -> Void
    @State private var followUp = ""

    private var followUpPlaceholder: String {
        guard thread.kind == .change else { return "Ask a follow-up" }
        return thread.changeStage.pendingChange == nil ? "Ask for another change" : "Refine this change"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            header
            Excerpt(text: thread.anchor.excerpt)
            ForEach(thread.turns) { turn in
                TurnView(turn: turn, agentName: thread.agentName, isChange: thread.kind == .change, stop: thread.stop)
            }
            if thread.kind == .change {
                ChangeReview(thread: thread, showFile: showFile)
            }
            if review.canSend(in: thread) {
                HStack(alignment: .bottom, spacing: Spacing.small) {
                    TextField(followUpPlaceholder, text: $followUp, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...6)
                        .onSubmit(sendFollowUp)
                    Button("Send", systemImage: "arrow.up", action: sendFollowUp)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.circle)
                        .controlSize(.small)
                        .disabled(followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Ask \(thread.agentName)")
                }
            }
        }
        .padding(Spacing.medium)
        .background(Color(nsColor: Palette.surface), in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: Palette.separator))
        }
    }

    private func sendFollowUp() {
        review.send(followUp, in: thread)
        followUp = ""
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            Button {
                reveal(thread.anchor)
            } label: {
                HStack(spacing: Spacing.xSmall) {
                    if thread.kind == .change {
                        Image(systemName: "pencil")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Change")
                    }
                    Text(thread.anchor.fileName)
                        .fontWeight(.medium)
                    Text(lineLabel)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
            .buttonStyle(.plain)
            .help("Show these lines in the diff")
            Spacer(minLength: 0)
            Button("Close Thread", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .foregroundStyle(.tertiary)
                .help("Close this thread")
        }
        .font(.callout)
    }

    private var lineLabel: String {
        let lines = thread.anchor.lineDescription.lowercased()
        return thread.anchor.side == .old ? "\(lines), before" : lines
    }
}

/// The first few selected lines, as a reminder of what was asked about.
private struct Excerpt: View {
    let text: String

    var body: some View {
        Text(text.split(separator: "\n", omittingEmptySubsequences: false).prefix(4).joined(separator: "\n"))
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(4)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall + 2)
            .background(Color(nsColor: Palette.well), in: .rect(cornerRadius: 6))
    }
}
