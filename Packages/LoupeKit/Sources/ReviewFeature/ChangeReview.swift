import DesignSystem
import DiffModel
import GitKit
import SwiftUI

/// The agent's change at the end of a change thread: what it edited, and commit, keep or reject.
struct ChangeReview: View {
    @Bindable var thread: ReviewThread
    let showFile: (String) -> Void

    var body: some View {
        switch thread.changeStage {
        case .none, .editing, .unchanged, .committed, .kept, .reverted, .failed:
            // Outcomes show on the turn that asked for the change.
            EmptyView()
        case .recording:
            Working(text: "Saving the files before the change…")
        case .reading:
            Working(text: "Reading the change…")
        case .reviewing(let change):
            pending(change, busyText: nil)
        case .committing(let change):
            pending(change, busyText: "Committing…")
        case .reverting(let change):
            pending(change, busyText: "Putting the files back…")
        }
    }

    private func pending(_ change: WorkingTreeChange, busyText: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ChangeSummary(change: change)
            ForEach(change.files.prefix(ChangedFile.listedFileLimit)) { file in
                ChangedFile(file: file, showFile: showFile)
            }
            if change.files.count > ChangedFile.listedFileLimit {
                Text("and \(change.files.count - ChangedFile.listedFileLimit) more files")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            if change.canCommitAlone {
                TextField("Commit message", text: $thread.commitMessage, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .disabled(busyText != nil)
            } else {
                Text(
                    "These edits build on lines that aren’t committed yet, so they can’t be committed on their own. "
                        + "Keep them to commit with the rest of your work."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            if let error = thread.changeError {
                Failure(message: error)
            }
            actions(change, busyText: busyText)
        }
        .padding(.top, Spacing.xSmall)
    }

    private func actions(_ change: WorkingTreeChange, busyText: String?) -> some View {
        let isBlocked = busyText != nil || thread.isRunning
        return HStack(spacing: Spacing.small) {
            if let busyText {
                Working(text: busyText)
            }
            Spacer(minLength: 0)
            Button("Reject", action: thread.rejectChange)
                .disabled(isBlocked)
                .help("Put back every file \(thread.agentName) changed")
            if change.canCommitAlone {
                Button("Commit", action: thread.commitChange)
                    .buttonStyle(.glassProminent)
                    .disabled(isBlocked || thread.commitMessage.trimmingCharacters(in: .whitespaces).isEmpty)
                    .help("Commit only this change, with your Git identity")
            } else {
                Button("Keep", action: thread.keepChange)
                    .buttonStyle(.glassProminent)
                    .disabled(isBlocked)
                    .help("Leave the change in the working tree, uncommitted")
            }
        }
        .controlSize(.small)
    }
}

/// "Changed 2 files", with the lines added and removed.
private struct ChangeSummary: View {
    let change: WorkingTreeChange

    var body: some View {
        HStack(spacing: Spacing.small) {
            Text(change.files.count == 1 ? "Changed 1 file" : "Changed \(change.files.count) files")
                .fontWeight(.medium)
            Spacer(minLength: 0)
            LineCountLabels(additions: change.additions, deletions: change.deletions)
        }
        .font(.callout)
    }
}

private struct LineCountLabels: View {
    let additions: Int
    let deletions: Int

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            Text("+\(additions)").foregroundStyle(Color(nsColor: Palette.addition))
            Text("−\(deletions)").foregroundStyle(Color(nsColor: Palette.deletion))
        }
        .font(.caption.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(additions) lines added, \(deletions) removed")
    }
}

/// One changed file: its name, which opens its diff, and its first few changed lines.
private struct ChangedFile: View {
    /// Files listed before the rest are counted.
    static let listedFileLimit = 6
    /// Changed lines previewed per file; the diff shows the rest.
    static let previewLineLimit = 8

    let file: FileDiff
    let showFile: (String) -> Void

    private var changedLines: [DiffLine] { file.lines.filter { $0.kind != .context } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                showFile(file.path)
            } label: {
                HStack(spacing: Spacing.xSmall) {
                    Text(file.fileName)
                        .fontWeight(.medium)
                    Text(file.directory)
                        .foregroundStyle(.tertiary)
                        .truncationMode(.head)
                    Spacer(minLength: Spacing.small)
                    LineCountLabels(additions: file.additions, deletions: file.deletions)
                }
                .lineLimit(1)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall + 1)
            .help("Show this file’s diff")
            preview
        }
        .background(Color(nsColor: Palette.well), in: .rect(cornerRadius: 6))
        .clipShape(.rect(cornerRadius: 6))
    }

    @ViewBuilder private var preview: some View {
        switch file.content {
        case .text:
            let lines = changedLines
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.prefix(Self.previewLineLimit).enumerated()), id: \.offset) { _, line in
                    PreviewLine(line: line)
                }
                if lines.count > Self.previewLineLimit {
                    Text("\(lines.count - Self.previewLineLimit) more changed lines")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, 3)
                }
            }
        case .binary:
            note("Binary file")
        default:
            EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, Spacing.small)
            .padding(.bottom, Spacing.xSmall)
    }
}

/// One added or removed line, tinted like the diff.
private struct PreviewLine: View {
    let line: DiffLine

    private var isAddition: Bool { line.kind == .addition }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
            Text(isAddition ? "+" : "−")
                .foregroundStyle(Color(nsColor: isAddition ? Palette.addition : Palette.deletion))
            Text(line.text.isEmpty ? " " : line.text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .font(.system(size: 11, design: .monospaced))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, 1)
        .background(Color(nsColor: isAddition ? Palette.additionBackground : Palette.deletionBackground))
    }
}

/// Git or the agent at work, with a small eclipse.
private struct Working: View {
    let text: String

    var body: some View {
        HStack(spacing: Spacing.small) {
            AgentStatusGlyph(.working)
                .frame(width: 14, height: 14)
            Text(text)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}

/// How a change ended, under the turn that asked for it.
struct ChangeOutcome: View {
    let stage: ChangeStage
    let agentName: String

    var body: some View {
        switch stage {
        case .unchanged:
            outcome("\(agentName) didn’t change any files.", systemImage: "circle.dashed")
        case .committed(let hash):
            outcome("Committed \(hash)", systemImage: "checkmark.circle")
        case .kept:
            outcome("Kept in the working tree, uncommitted", systemImage: "tray.and.arrow.down")
        case .reverted:
            outcome("Rejected. The files are back as they were.", systemImage: "arrow.uturn.backward")
        case .failed(let message):
            Failure(message: message)
        default:
            EmptyView()
        }
    }

    private func outcome(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
    }
}

private struct Failure: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(Color(nsColor: Palette.deletion))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}
