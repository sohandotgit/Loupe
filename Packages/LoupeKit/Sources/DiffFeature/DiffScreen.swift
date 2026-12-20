import AppKit
import Combine
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// The review window: file sidebar, the side-by-side diff in a card, and the thread.
///
/// There are no columns or dividers. The sidebar and thread sit on the moon's ground and the diff
/// floats between them in a rounded card, so the window reads as one surface rather than three
/// panes. Both sides slide away with the toolbar buttons or their shortcuts, and the card grows
/// into the space. Until a repository is open neither side has anything to show, so the welcome
/// sits alone on the ground. While no diff is on screen, such as when there are no changes, both
/// sides stay hidden unless asked for; they come back as they were left once a diff shows.
public struct DiffScreen: View {
    static let sidebarWidth: CGFloat = 250
    static let threadWidth: CGFloat = 300
    /// Room for the moon's horizon to rise and set again, mostly behind the card.
    static let moonSize = CGSize(width: 540, height: 140)

    private let model: DiffScreenModel
    /// Whether each side shows alongside a diff.
    @State private var isSidebarVisible = true
    @State private var isInspectorPresented = true
    /// Whether each side was asked for while no diff is on screen. Cleared when a diff shows.
    @State private var revealsSidebarWithoutDiff = false
    @State private var revealsThreadWithoutDiff = false
    @State private var isImporterPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: DiffScreenModel) {
        self.model = model
    }

    private var hasRepository: Bool { model.repository != nil }
    private var hasDiff: Bool { model.selectedFile != nil }
    private var showsSidebar: Bool {
        hasRepository && (hasDiff ? isSidebarVisible : revealsSidebarWithoutDiff)
    }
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
            DiffDetail(model: model, openRepository: { isImporterPresented = true })
                .frame(maxWidth: .infinity)
            if showsThread {
                ThreadInspector()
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
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: showsSidebar)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: showsThread)
        .onChange(of: hasDiff) { _, hasDiff in
            if hasDiff {
                revealsSidebarWithoutDiff = false
                revealsThreadWithoutDiff = false
            }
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
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button("Files", systemImage: "sidebar.leading") {
                if hasDiff { isSidebarVisible.toggle() } else { revealsSidebarWithoutDiff.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .disabled(!hasRepository)
            .help(showsSidebar ? "Hide the files" : "Show the files")
        }
        ToolbarItem(placement: .navigation) {
            Button("Open Repository…", systemImage: "folder") {
                isImporterPresented = true
            }
            .keyboardShortcut("o")
            .help("Open a Git repository")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Refresh", systemImage: "arrow.clockwise") {
                model.refresh()
            }
            .keyboardShortcut("r")
            .disabled(model.repository == nil || model.isLoading)
            .help("Read the changes again")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Thread", systemImage: "sidebar.trailing") {
                if hasDiff { isInspectorPresented.toggle() } else { revealsThreadWithoutDiff.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(!hasRepository)
            .help(showsThread ? "Hide the thread" : "Show the thread")
        }
    }
}

#Preview {
    let model = DiffScreenModel(git: PreviewGitService())
    model.open(URL(fileURLWithPath: "/tmp/orbit"))
    return DiffScreen(model: model)
        .frame(width: 1200, height: 760)
}
