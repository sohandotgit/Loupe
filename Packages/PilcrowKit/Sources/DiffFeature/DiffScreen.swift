import AppKit
import Combine
import DesignSystem
import DiffModel
import GitKit
import ReviewFeature
import SwiftUI
import UniformTypeIdentifiers

/// The review window: file sidebar, the side-by-side diff in a card, and the thread.
///
/// There are no columns or dividers. The sidebar and thread sit on the moon's ground and the diff
/// floats between them in a rounded card, so the window reads as one surface rather than three
/// panes. Both sides slide away with the toolbar buttons or their shortcuts, and the card grows
/// into the space. Until a repository is open neither side has anything to show, so the welcome
/// sits alone on the ground. While no diff is on screen, such as when there are no changes, there
/// are no lines to ask about, so the thread stays hidden unless asked for; it comes back as it was
/// left once a diff shows.
public struct DiffScreen: View {
    static let sidebarWidth: CGFloat = 250
    static let threadWidth: CGFloat = 300
    /// Room for the moon's horizon to rise and set again, mostly behind the card.
    static let moonSize = CGSize(width: 540, height: 140)

    private let model: DiffScreenModel
    private let review: ReviewModel
    @State private var isSidebarVisible = true
    /// A thread's lines to select once their file's diff is on screen.
    @State private var pendingReveal: DiffAnchor?
    /// Whether the thread shows alongside a diff.
    @State private var isInspectorPresented = true
    /// Whether the thread was asked for while no diff is on screen, until a diff shows.
    @State private var revealsThreadWithoutDiff = false
    @State private var isImporterPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: DiffScreenModel, review: ReviewModel) {
        self.model = model
        self.review = review
    }

    private var hasRepository: Bool { model.repository != nil }
    /// While editing by hand, the toolbar waits, so nothing moves the diff under the editor.
    private var isEditing: Bool { review.editing != nil }
    private var hasDiff: Bool { model.selectedFile != nil }
    private var showsSidebar: Bool { isSidebarVisible && hasRepository }
    private var showsThread: Bool {
        hasRepository && (hasDiff ? isInspectorPresented : revealsThreadWithoutDiff)
    }

    public var body: some View {
        HStack(spacing: 0) {
            if showsSidebar {
                FileSidebar(model: model, openRepository: { isImporterPresented = true })
                    .frame(width: Self.sidebarWidth)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            DiffDetail(model: model, review: review, openRepository: { isImporterPresented = true })
                .frame(maxWidth: .infinity)
            if showsThread {
                ThreadPanel(review: review, reveal: reveal, showFile: showFile)
                    .frame(width: Self.threadWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(alignment: .bottomLeading) {
            // The one texture in the app: a moon rising low at the window's bottom left. It belongs to
            // the ground, not the sidebar, so its curve carries on behind the card instead of stopping
            // at an edge.
            CraterField()
                .frame(width: Self.moonSize.width, height: Self.moonSize.height)
        }
        .background(LunarBackground())
        // Editing by hand takes over the window: the editor floats over everything, blurred behind it.
        .overlay { LineEditorOverlay(review: review) }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: showsSidebar)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: showsThread)
        .onChange(of: hasDiff) { _, hasDiff in
            if hasDiff { revealsThreadWithoutDiff = false }
        }
        .onChange(of: model.repository, initial: true) { _, repository in
            review.setRepository(repository?.rootURL)
        }
        .onChange(of: model.selectedFileID) { _, fileID in
            // A selection belongs to one file's lines, unless a thread is bringing its own file up.
            if pendingReveal?.path != fileID { review.clearSelection() }
        }
        .onChange(of: model.document?.id) { applyPendingReveal() }
        .onChange(of: review.workingTreeVersion) {
            // The agent edited files, or a change was committed or rejected.
            model.refresh()
        }
        .navigationTitle(model.title)
        // The sidebar's header names the repository and branches; the toolbar repeats them only while it's hidden.
        .navigationSubtitle(showsSidebar ? "" : model.subtitle)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar { toolbar }
        .tint(Color(nsColor: Palette.accent))
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.open(url) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.open(url)
            return true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Coming back from an editor or terminal is when changes appear.
            model.refresh()
            review.refreshChanges()
        }
    }

    /// Brings up a thread's file and selects the lines it's about.
    private func reveal(_ anchor: DiffAnchor) {
        guard model.snapshot?.files.contains(where: { $0.id == anchor.path }) == true else { return }
        pendingReveal = anchor
        model.select(fileID: anchor.path)
        applyPendingReveal()
    }

    /// Brings up a file's diff, if it's in the diff on screen.
    private func showFile(_ path: String) {
        guard model.snapshot?.files.contains(where: { $0.id == path }) == true else { return }
        model.select(fileID: path)
    }

    private func applyPendingReveal() {
        guard let anchor = pendingReveal, let document = model.document, document.file.id == anchor.path else {
            return
        }
        pendingReveal = nil
        if let selection = document.selection(for: anchor) { review.show(selection) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button("Files", systemImage: "sidebar.leading") {
                isSidebarVisible.toggle()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .disabled(!hasRepository || isEditing)
            .help(showsSidebar ? "Hide the files" : "Show the files")
        }
        ToolbarItem(placement: .navigation) {
            Button("Open Repository…", systemImage: "folder") {
                isImporterPresented = true
            }
            .keyboardShortcut("o")
            .disabled(isEditing)
            .help("Open a Git repository")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Refresh", systemImage: "arrow.clockwise") {
                model.refresh()
            }
            .keyboardShortcut("r")
            .disabled(model.repository == nil || model.isLoading || isEditing)
            .help("Read the changes again")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Thread", systemImage: "sidebar.trailing") {
                if hasDiff { isInspectorPresented.toggle() } else { revealsThreadWithoutDiff.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(!hasRepository || isEditing)
            .help(showsThread ? "Hide the thread" : "Show the thread")
        }
    }
}

#Preview {
    let model = DiffScreenModel(git: PreviewGitService())
    model.open(URL(fileURLWithPath: "/tmp/orbit"))
    return DiffScreen(model: model, review: ReviewModel(agent: PreviewAgent(), changes: PreviewGitService()))
        .frame(width: 1200, height: 760)
}
