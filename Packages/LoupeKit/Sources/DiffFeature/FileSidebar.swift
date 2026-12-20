import DesignSystem
import DiffModel
import SwiftUI

/// The left side, on the window's ground: the repository, what it's compared with, review progress, and the changed files by folder.
struct FileSidebar: View {
    let model: DiffScreenModel
    let openRepository: () -> Void
    @State private var collapsedFolders: Set<String> = []

    var body: some View {
        List(selection: Binding(get: { model.selectedFileID }, set: { model.select(fileID: $0) })) {
            ForEach(model.fileGroups) { group in
                Section(isExpanded: expansion(of: group.directory)) {
                    ForEach(group.files) { file in
                        FileRow(
                            file: file, isViewed: model.viewedFileIDs.contains(file.id),
                            isSelected: model.selectedFileID == file.id
                        )
                        .tag(file.id)
                        .contextMenu {
                            Toggle("Viewed", isOn: viewedBinding(for: file.id))
                        }
                    }
                } header: {
                    Text(group.directory.isEmpty ? "/" : group.directory)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .help(group.directory)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(alignment: .bottomLeading) {
            // The one texture in the app: a moon rising low in the sidebar, under the files.
            CraterField()
                .frame(height: 140)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.repository != nil { header }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let snapshot = model.snapshot, let count = snapshot.commitCount {
                CommitsRow(count: count, commits: snapshot.commits, base: model.baseBranch ?? "")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            RepositoryMenu(model: model, openRepository: openRepository)
            Picker("Changes", selection: Binding(get: { model.mode }, set: { model.select(mode: $0) })) {
                ForEach(DiffScreenModel.Mode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            FilterField("Filter files", text: Binding(get: { model.filterText }, set: { model.filterText = $0 }))
            if let snapshot = model.snapshot, !snapshot.files.isEmpty {
                ReviewProgress(
                    viewed: model.viewedCount, total: snapshot.files.count,
                    additions: snapshot.additions, deletions: snapshot.deletions)
            }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.top, Spacing.xSmall)
        .padding(.bottom, Spacing.medium)
    }

    private func expansion(of directory: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedFolders.contains(directory) },
            set: { isExpanded in
                if isExpanded { collapsedFolders.remove(directory) } else { collapsedFolders.insert(directory) }
            })
    }

    private func viewedBinding(for fileID: FileDiff.ID) -> Binding<Bool> {
        Binding(
            get: { model.viewedFileIDs.contains(fileID) },
            set: { model.setViewed($0, fileID: fileID) })
    }
}

/// The repository name and what it's compared with; opens another repository or changes the base.
struct RepositoryMenu: View {
    let model: DiffScreenModel
    let openRepository: () -> Void

    var body: some View {
        Menu {
            Button("Open Another Repository…", action: openRepository)
            if model.mode == .branch, !model.baseOptions.isEmpty {
                Picker(
                    "Compare With",
                    selection: Binding(get: { model.baseBranch }, set: { model.select(baseBranch: $0) })
                ) {
                    ForEach(model.baseOptions, id: \.self) { branch in
                        Text(branch).tag(Optional(branch))
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.small) {
                LoupeMark()
                    .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Text(comparison)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: Spacing.xSmall)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("Open another repository or choose what to compare with")
    }

    private var comparison: String {
        let head = model.currentBranch ?? "detached HEAD"
        guard model.mode == .branch, let base = model.baseBranch else { return head }
        return "\(head) → \(base)"
    }
}

/// A waxing moon, "2 of 5 viewed", the total change, and a thin progress bar.
struct ReviewProgress: View {
    let viewed: Int
    let total: Int
    let additions: Int
    let deletions: Int

    var body: some View {
        VStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.xSmall) {
                MoonPhase(Double(viewed) / Double(max(total, 1)))
                    .frame(width: 12, height: 12)
                    .padding(.trailing, 2)
                Text("\(viewed) of \(total) viewed")
                Spacer(minLength: Spacing.xSmall)
                Text("+\(LineCounts.compact(additions))").foregroundStyle(Color(nsColor: Palette.addition))
                Text("−\(LineCounts.compact(deletions))").foregroundStyle(Color(nsColor: Palette.deletion))
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(.tertiary)
            ProgressView(value: Double(viewed), total: Double(max(total, 1)))
                .progressViewStyle(.linear)
                .controlSize(.mini)
                .tint(Color(nsColor: Palette.accent))
                .accessibilityLabel("\(viewed) of \(total) files viewed")
        }
    }
}

/// One changed file: its moon, name and change bar.
///
/// The moon is new until the file is opened, half while it's on screen and full once it's marked
/// viewed. Its outline carries the change: Sea for a new file, Dust for a deleted one.
struct FileRow: View {
    let file: FileDiff
    let isViewed: Bool
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Spacing.small) {
            FileMoon(change: file.change, fraction: isViewed ? 1 : isSelected ? 0.5 : 0)
            Text(file.fileName)
                .font(.system(size: 13))
                .foregroundStyle(isViewed ? .tertiary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Spacing.xSmall)
            ChangeBar(additions: file.additions, deletions: file.deletions)
        }
        .frame(minHeight: 22)
        .help(file.path)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isViewed ? "Viewed" : "")
    }
}

/// A file's review moon, outlined in its change colour.
struct FileMoon: View {
    let change: FileChange
    let fraction: Double

    var body: some View {
        MoonPhase(fraction)
            .overlay {
                if let outline {
                    Circle().strokeBorder(outline, lineWidth: 1.2)
                }
            }
            .frame(width: 10, height: 10)
            .accessibilityElement()
            .accessibilityLabel(change.label)
    }

    private var outline: Color? {
        switch change {
        case .added, .untracked, .copied: Color(nsColor: Palette.addition)
        case .deleted: Color(nsColor: Palette.deletion)
        case .modified, .renamed: nil
        }
    }
}

/// Five blocks showing the share of added and removed lines, like a pull request's file list.
struct ChangeBar: View {
    static let blockCount = 5

    let additions: Int
    let deletions: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<Self.blockCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(color(forBlock: index))
                    .frame(width: 4, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(additions) lines added, \(deletions) removed")
    }

    private func color(forBlock index: Int) -> Color {
        let blocks = Self.blocks(additions: additions, deletions: deletions)
        if index < blocks.added { return Color(nsColor: Palette.addition) }
        if index < blocks.added + blocks.removed { return Color(nsColor: Palette.deletion) }
        return Color(nsColor: Palette.well)
    }

    /// Up to five blocks, one per changed line for small changes, split by the added share.
    static func blocks(additions: Int, deletions: Int) -> (added: Int, removed: Int) {
        let total = additions + deletions
        guard total > 0 else { return (0, 0) }
        let filled = min(total, blockCount)
        var added = Int((Double(filled) * Double(additions) / Double(total)).rounded())
        // Never hide a side completely when it has lines.
        if additions > 0, added == 0 { added = 1 }
        if deletions > 0, added == filled { added = filled - 1 }
        return (added, filled - added)
    }
}

/// `+12 −4`, in the addition and deletion colours.
struct LineCounts: View {
    let file: FileDiff

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            if file.additions > 0 {
                Text("+\(Self.compact(file.additions))").foregroundStyle(Color(nsColor: Palette.addition))
            }
            if file.deletions > 0 {
                Text("−\(Self.compact(file.deletions))").foregroundStyle(Color(nsColor: Palette.deletion))
            }
        }
        .font(.caption.monospacedDigit())
    }

    /// `1,234` up to five digits, then `20K`, so long file names keep their room.
    static func compact(_ count: Int) -> String {
        count < 10_000 ? count.formatted() : count.formatted(.number.notation(.compactName))
    }
}

extension FileChange {
    var label: String {
        switch self {
        case .added: "Added"
        case .deleted: "Deleted"
        case .modified: "Modified"
        case .renamed: "Renamed"
        case .copied: "Copied"
        case .untracked: "Untracked"
        }
    }
}
