import DesignSystem
import DiffModel
import DiffTextView
import Highlighting
import ReviewFeature
import SwiftUI

/// The main area: the selected file's diff in a rounded card, or a message saying why there's none.
struct DiffDetail: View {
    let model: DiffScreenModel
    let review: ReviewModel
    let openRepository: () -> Void

    var body: some View {
        Group {
            if model.repository == nil {
                if model.isLoading {
                    ReadingChanges()
                } else if let message = model.errorMessage {
                    ContentUnavailableView {
                        Label {
                            Text("Couldn’t Open the Repository")
                        } icon: {
                            Asteroid()
                                .frame(width: 80, height: 64)
                        }
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Choose Another Folder…", action: openRepository)
                    }
                } else {
                    ContentUnavailableView {
                        Label {
                            Text("No Repository Open")
                        } icon: {
                            WelcomeMoon()
                                .frame(width: 120, height: 72)
                        }
                    } description: {
                        Text("Open a Git repository, or drop its folder here, to review its changes.")
                    } actions: {
                        Button("Open Repository…", action: openRepository)
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else if let message = model.errorMessage {
                ContentUnavailableView {
                    Label {
                        Text("Couldn’t Load the Changes")
                    } icon: {
                        Asteroid()
                            .frame(width: 80, height: 64)
                    }
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again", action: model.refresh)
                }
            } else if let file = model.selectedFile {
                FileCard(
                    file: file, document: model.document, highlights: model.highlights, review: review,
                    isViewed: Binding(
                        get: { model.viewedFileIDs.contains(file.id) },
                        set: { model.setViewed($0, fileID: file.id) }))
            } else if let snapshot = model.snapshot, snapshot.files.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("No Changes")
                    } icon: {
                        BlackHole()
                            .frame(width: 96, height: 64)
                    }
                } description: {
                    Text(
                        model.mode == .workingTree
                            ? "The working tree matches the last commit."
                            : "This branch has no changes since it left \(model.baseBranch ?? "its base").")
                }
            } else {
                ReadingChanges()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A small moon in orbit while git reads the repository.
struct ReadingChanges: View {
    var body: some View {
        VStack(spacing: Spacing.medium) {
            OrbitIndicator()
                .frame(width: 64, height: 64)
            Text("Reading changes…")
                .foregroundStyle(.secondary)
        }
    }
}

/// One file's header and diff, on the card surface.
struct FileCard: View {
    let file: FileDiff
    let document: SideBySideDocument?
    let highlights: DiffHighlights?
    let review: ReviewModel
    @Binding var isViewed: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: Palette.surface))
        .clipShape(.rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: Palette.separator))
        }
        // The same margin on every side, so the card floats evenly on the ground.
        .padding(Spacing.medium)
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            Text(file.fileName)
                .fontWeight(.medium)
            Text(file.directory)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.head)
            if let note = changeNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.small)
            LineCounts(file: file)
            Toggle("Viewed", isOn: $isViewed)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help("Mark this file as reviewed")
        }
        .padding(.horizontal, Spacing.large)
        .frame(height: 44)
    }

    private var changeNote: String? {
        switch file.change {
        case .renamed: file.oldPath.map { "Renamed from \($0)" }
        case .copied: file.oldPath.map { "Copied from \($0)" }
        case .added: "New file"
        case .deleted: "Deleted"
        case .untracked: "Untracked"
        case .modified: nil
        }
    }

    @ViewBuilder private var content: some View {
        switch file.content {
        case .text where file.hunks.isEmpty:
            message(emptyMessage, systemImage: "doc")
        case .text:
            if let document, document.file.id == file.id {
                SideBySideDiff(
                    document: document,
                    highlights: highlights,
                    selection: review.selection,
                    onSelect: review.select,
                    accessoryPlacement: review.accessoryPlacement
                ) {
                    SelectionComposer(review: review, document: document)
                }
            } else {
                ProgressView()
            }
        case .binary:
            message("Binary file not shown", systemImage: "doc.zipper")
        case .tooLarge(let byteCount):
            message(
                "Too large to show (\(Int64(byteCount).formatted(.byteCount(style: .file))))",
                systemImage: "doc.badge.ellipsis")
        case .conflicted:
            message(
                "This file has an unresolved merge conflict. Resolve it, then refresh.",
                systemImage: "exclamationmark.triangle")
        case .unreadable(let reason):
            message("Couldn’t read this file: \(reason)", systemImage: "exclamationmark.triangle")
        }
    }

    private var emptyMessage: String {
        if file.hasModeChange, let oldMode = file.oldMode, let newMode = file.newMode {
            return "File mode changed from \(oldMode) to \(newMode)"
        }
        switch file.change {
        case .renamed: return "Renamed with no content changes"
        case .copied: return "Copied with no content changes"
        case .added, .untracked: return "Empty file"
        case .deleted: return "Deleted empty file"
        case .modified: return "No content changes"
        }
    }

    private func message(_ text: String, systemImage: String) -> some View {
        ContentUnavailableView(text, systemImage: systemImage)
    }
}
