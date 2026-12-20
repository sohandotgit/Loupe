import DiffModel

extension DiffScreenModel {
    /// Files whose paths match ``filterText``.
    public var filteredFiles: [FileDiff] {
        let files = snapshot?.files ?? []
        guard !filterText.isEmpty else { return files }
        return files.filter { PathFilter.matches($0.path, query: filterText) }
    }

    /// ``filteredFiles`` grouped by folder, in the order each folder first appears.
    public var fileGroups: [FileGroup] {
        FileGroup.grouping(filteredFiles)
    }

    public var viewedCount: Int {
        snapshot?.files.count(where: { viewedFileIDs.contains($0.id) }) ?? 0
    }
}

/// The changed files in one folder.
public struct FileGroup: Identifiable, Sendable {
    /// The folder's path, or an empty string for the repository root.
    public let directory: String
    public var files: [FileDiff]

    public var id: String { directory }

    /// Groups files by folder.
    ///
    /// Sorting by full path can split a folder's files around a
    /// subfolder's, so each folder collects all of its files in one group.
    static func grouping(_ files: [FileDiff]) -> [FileGroup] {
        var indices: [String: Int] = [:]
        var groups: [FileGroup] = []
        for file in files {
            if let index = indices[file.directory] {
                groups[index].files.append(file)
            } else {
                indices[file.directory] = groups.count
                groups.append(FileGroup(directory: file.directory, files: [file]))
            }
        }
        return groups
    }
}
