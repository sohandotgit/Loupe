import DiffModel
import Foundation
import GitKit
import Highlighting
import Observation

/// State for one review window: the open repository, what it's compared with, and the file on screen.
///
/// Git work and diff preparation run in ``GitServicing`` and off the main actor; this model only
/// swaps finished snapshots in. Starting a new load cancels the one in flight.
@Observable
public final class DiffScreenModel {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case workingTree
        case branch

        public var id: Self { self }

        public var title: String {
            switch self {
            case .workingTree: "Uncommitted"
            case .branch: "Branch"
            }
        }
    }

    /// Files larger than this are prepared off the main actor; smaller ones are ready instantly.
    static let inlinePreparationLineLimit = 4000

    public private(set) var repository: Repository?
    public private(set) var currentBranch: String?
    public private(set) var branches: [String] = []
    public private(set) var mode: Mode = .workingTree
    public private(set) var baseBranch: String?
    public private(set) var snapshot: DiffSnapshot?
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    public private(set) var selectedFileID: FileDiff.ID?
    public private(set) var document: SideBySideDocument?
    /// The syntax colours of the file on screen, once they're ready.
    public internal(set) var highlights: DiffHighlights?
    /// Files the user marked as viewed.
    ///
    /// A file drops out when its diff changes.
    public private(set) var viewedFileIDs: Set<FileDiff.ID> = []
    /// Fuzzy filter over file paths, typed in the sidebar.
    public var filterText = ""

    private let git: any GitServicing
    let highlighter: any SyntaxHighlighting
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var documentTask: Task<Void, Never>?
    @ObservationIgnored var highlightTask: Task<Void, Never>?
    @ObservationIgnored private var documents: [FileDiff.ID: SideBySideDocument] = [:]
    @ObservationIgnored var highlightsByFile: [FileDiff.ID: DiffHighlights] = [:]

    public init(git: any GitServicing, highlighter: any SyntaxHighlighting = SyntaxHighlighter()) {
        self.git = git
        self.highlighter = highlighter
    }

    // MARK: Derived state

    public var selectedFile: FileDiff? {
        guard let selectedFileID else { return nil }
        return snapshot?.files.first { $0.id == selectedFileID }
    }

    /// Branches the current one can be compared with.
    public var baseOptions: [String] {
        branches.filter { $0 != currentBranch }
    }

    public var title: String { repository?.name ?? "Pilcrow" }

    public var subtitle: String {
        guard repository != nil else { return "" }
        let head = currentBranch ?? "detached HEAD"
        switch mode {
        case .workingTree: return "Working tree on \(head)"
        case .branch: return baseBranch.map { "\(head) into \($0)" } ?? head
        }
    }

    // MARK: Intents

    /// Opens the repository containing `url` and shows its working tree changes.
    public func open(_ url: URL) {
        start(.open(url))
    }

    /// Reads branches and the diff again, keeping the selected file when it still has changes.
    ///
    /// A load already in flight is replaced, since the files may have changed after it started.
    public func refresh() {
        guard let repository else { return }
        start(.reload(repository))
    }

    public func select(mode: Mode) {
        guard mode != self.mode else { return }
        self.mode = mode
        reloadSnapshot()
    }

    public func select(baseBranch: String?) {
        guard baseBranch != self.baseBranch else { return }
        self.baseBranch = baseBranch
        if mode == .branch { reloadSnapshot() }
    }

    public func setViewed(_ isViewed: Bool, fileID: FileDiff.ID) {
        if isViewed {
            viewedFileIDs.insert(fileID)
        } else {
            viewedFileIDs.remove(fileID)
        }
    }

    public func select(fileID: FileDiff.ID?) {
        guard fileID != selectedFileID else { return }
        selectedFileID = fileID
        prepareDocument()
    }

    // MARK: Loading

    private enum Job: Sendable {
        case open(URL)
        case reload(Repository)
        case snapshot(Repository)
    }

    private func start(_ job: Job) {
        loadTask?.cancel()
        loadTask = Task {
            switch job {
            case .open(let url): await openRepository(at: url)
            case .reload(let repository): await reload(repository)
            case .snapshot(let repository): await loadSnapshot(of: repository)
            }
        }
    }

    /// Waits for the load in flight, for tests.
    func waitForLoad() async {
        await loadTask?.value
    }

    private func reloadSnapshot() {
        guard let repository else { return }
        start(.snapshot(repository))
    }

    private func openRepository(at url: URL) async {
        isLoading = true
        errorMessage = nil
        do {
            let opened = try await git.openRepository(at: url)
            guard !Task.isCancelled else { return }
            repository = opened
            snapshot = nil
            selectedFileID = nil
            document = nil
            documents = [:]
            highlightsByFile = [:]
            baseBranch = nil
            mode = .workingTree
            await reload(opened)
        } catch {
            finishLoading(with: error)
        }
    }

    private func reload(_ repository: Repository) async {
        isLoading = true
        do {
            let current = try await git.currentBranch(in: repository)
            let all = try await git.branches(in: repository)
            var base = baseBranch
            if base == nil || !all.contains(base ?? "") || base == current {
                base = try await git.defaultBaseBranch(in: repository, for: current)
            }
            guard !Task.isCancelled else { return }
            currentBranch = current
            branches = all
            baseBranch = base
        } catch {
            finishLoading(with: error)
            return
        }
        await loadSnapshot(of: repository)
    }

    private func loadSnapshot(of repository: Repository) async {
        let source: DiffSource
        switch mode {
        case .workingTree:
            source = .workingTree
        case .branch:
            guard let baseBranch else {
                snapshot = nil
                prepareDocument()
                isLoading = false
                errorMessage = "There’s no other branch to compare with."
                return
            }
            source = .branch(head: "HEAD", base: baseBranch)
        }
        isLoading = true
        do {
            let loaded = try await git.snapshot(of: source, in: repository)
            guard !Task.isCancelled else { return }
            apply(loaded)
            isLoading = false
        } catch {
            finishLoading(with: error)
        }
    }

    /// Shows a load error, unless the load was cancelled because a newer one replaced it.
    private func finishLoading(with error: GitError) {
        guard !Task.isCancelled else { return }
        isLoading = false
        errorMessage = error.localizedDescription
        snapshot = nil
        prepareDocument()
    }

    private func apply(_ loaded: DiffSnapshot) {
        errorMessage = nil
        let previous = Dictionary(
            (snapshot?.files ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        viewedFileIDs = Set(
            loaded.files.filter { viewedFileIDs.contains($0.id) && previous[$0.id] == $0 }.map(\.id))
        snapshot = loaded
        // Keep prepared documents for files that didn't change, so a refresh after switching back
        // to the app neither rebuilds a large file nor loses the scroll position.
        let unchanged = loaded.files.filter { file in documents[file.id]?.file == file }
        documents = Dictionary(
            uniqueKeysWithValues: unchanged.compactMap { file in documents[file.id].map { (file.id, $0) } })
        highlightsByFile = highlightsByFile.filter { id, _ in documents[id] != nil }
        if !loaded.files.contains(where: { $0.id == selectedFileID }) {
            selectedFileID = loaded.files.first?.id
        }
        prepareDocument()
    }

    // MARK: Documents

    private func prepareDocument() {
        documentTask?.cancel()
        guard let file = selectedFile else {
            document = nil
            highlightTask?.cancel()
            highlights = nil
            return
        }
        highlight(file)
        if let cached = documents[file.id] {
            document = cached
            return
        }
        if file.lines.count <= Self.inlinePreparationLineLimit {
            store(SideBySideDocument(file: file))
            return
        }
        documentTask = Task {
            let prepared = await Self.prepare(file)
            guard !Task.isCancelled else { return }
            store(prepared)
        }
    }

    private func store(_ prepared: SideBySideDocument) {
        documents[prepared.file.id] = prepared
        if prepared.file.id == selectedFileID { document = prepared }
    }

    @concurrent
    private nonisolated static func prepare(_ file: FileDiff) async -> SideBySideDocument {
        SideBySideDocument(file: file)
    }
}
