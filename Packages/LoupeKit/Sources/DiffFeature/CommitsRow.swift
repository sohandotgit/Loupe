import DesignSystem
import DiffModel
import SwiftUI

/// "7 commits since main", expanding to the commit list.
struct CommitsRow: View {
    let count: Int
    let commits: [CommitSummary]
    let base: String
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.xSmall) {
                    ForEach(commits) { commit in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                            Text(commit.shortID)
                                .font(.system(size: 11).monospaced())
                                .foregroundStyle(.tertiary)
                            Text(commit.subject)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .help(commit.subject)
                        }
                        .textSelection(.enabled)
                    }
                    if count > commits.count {
                        Text("and \(count - commits.count) older")
                            .foregroundStyle(.tertiary)
                    }
                }
                .font(.system(size: 11.5))
                .padding(.top, Spacing.xSmall)
            }
            .frame(maxHeight: 180)
        } label: {
            Label(title, systemImage: "arrow.triangle.branch")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .disabled(commits.isEmpty)
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.medium)
    }

    private var title: String {
        let commitWord = count == 1 ? "commit" : "commits"
        return base.isEmpty ? "\(count) \(commitWord)" : "\(count) \(commitWord) since \(base)"
    }
}
