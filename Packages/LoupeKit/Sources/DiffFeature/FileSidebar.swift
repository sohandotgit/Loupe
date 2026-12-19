import DesignSystem
import DiffModel
import SwiftUI

/// The left column: what to compare, then the changed files.
struct FileSidebar: View {
    let model: DiffScreenModel

    var body: some View {
        List(selection: Binding(get: { model.selectedFileID }, set: { model.select(fileID: $0) })) {
            ForEach(model.snapshot?.files ?? []) { file in
                FileRow(file: file)
                    .tag(file.id)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.repository != nil { comparisonControls }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let snapshot = model.snapshot { summary(of: snapshot) }
        }
    }

    private var comparisonControls: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Picker("Changes", selection: Binding(get: { model.mode }, set: { model.select(mode: $0) })) {
                ForEach(DiffScreenModel.Mode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if model.mode == .branch, !model.baseOptions.isEmpty {
                Picker(
                    "Into", selection: Binding(get: { model.baseBranch }, set: { model.select(baseBranch: $0) })
                ) {
                    ForEach(model.baseOptions, id: \.self) { branch in
                        Text(branch).tag(Optional(branch))
                    }
                }
                .help("The branch these changes would merge into")
            }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }

    private func summary(of snapshot: DiffSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxSmall) {
            Text(snapshot.files.count == 1 ? "1 file changed" : "\(snapshot.files.count) files changed")
            if let commits = snapshot.commitCount {
                Text(commits == 1 ? "1 commit since the merge base" : "\(commits) commits since the merge base")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.medium)
    }
}

/// One changed file in the sidebar.
struct FileRow: View {
    let file: FileDiff

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: file.change.symbolName)
                .foregroundStyle(.secondary)
                .imageScale(.small)
                .help(file.change.label)
            VStack(alignment: .leading, spacing: 1) {
                Text(file.fileName)
                    .lineLimit(1)
                if !file.directory.isEmpty {
                    Text(file.directory)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            Spacer(minLength: Spacing.xSmall)
            LineCounts(file: file)
        }
        .accessibilityElement(children: .combine)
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
    var symbolName: String {
        switch self {
        case .added: "plus.circle"
        case .deleted: "minus.circle"
        case .modified: "pencil.circle"
        case .renamed: "arrow.right.circle"
        case .copied: "doc.on.doc"
        case .untracked: "circle.dashed"
        }
    }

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
