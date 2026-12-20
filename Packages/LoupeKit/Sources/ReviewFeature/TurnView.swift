import DesignSystem
import SwiftUI

/// A question and the agent's answer, which streams in as it's written.
struct TurnView: View {
    let turn: ReviewTurn
    let agentName: String
    let stop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(turn.question)
                .fontWeight(.medium)
                .textSelection(.enabled)
            ForEach(Array(turn.parts.enumerated()), id: \.offset) { _, part in
                switch part {
                case .text(let markdown):
                    MarkdownView(markdown: markdown)
                case .tool(let summary):
                    Label(summary, systemImage: "doc.text.magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            status
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var status: some View {
        switch turn.state {
        case .running:
            HStack(spacing: Spacing.small) {
                AgentStatusGlyph(.working)
                    .frame(width: 14, height: 14)
                Text(turn.parts.isEmpty ? "\(agentName) is reading…" : "\(agentName) is answering…")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Stop", action: stop)
                    .controlSize(.small)
            }
            .font(.caption)
        case .finished:
            EmptyView()
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(Color(nsColor: Palette.deletion))
                .textSelection(.enabled)
        case .stopped:
            Text("Stopped")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

/// An answer's Markdown: paragraphs with inline styles, headings, list items and code blocks.
struct MarkdownView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(Array(MarkdownBlock.parse(markdown).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text):
                    Text(Self.inline(text))
                case .heading(let text):
                    Text(Self.inline(text)).fontWeight(.semibold)
                case .listItem(let marker, let text):
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                        Text(marker).foregroundStyle(.secondary)
                        Text(Self.inline(text))
                    }
                case .code(_, let text):
                    ScrollView(.horizontal) {
                        Text(text)
                            .font(.system(size: 11, design: .monospaced))
                            .fixedSize()
                            .padding(Spacing.small)
                    }
                    .scrollIndicators(.never)
                    .background(Color(nsColor: Palette.well), in: .rect(cornerRadius: 6))
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
