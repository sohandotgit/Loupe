import AppKit
import Combine
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// The review window: file sidebar, the side-by-side diff in a card, and the thread inspector.
///
/// The sidebar and inspector are the system's own split view columns, so they collapse with the
/// standard toolbar buttons and keyboard shortcuts.
public struct DiffScreen: View {
    private let model: DiffScreenModel
    @State private var isInspectorPresented = true
    @State private var isImporterPresented = false
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    public init(model: DiffScreenModel) {
        self.model = model
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            FileSidebar(model: model, openRepository: { isImporterPresented = true })
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 380)
        } detail: {
            DiffDetail(model: model, openRepository: { isImporterPresented = true })
                .background(HorizonBackground())
        }
        .inspector(isPresented: $isInspectorPresented) {
            ThreadInspector()
                .inspectorColumnWidth(min: 260, ideal: 320, max: 440)
        }
        .navigationTitle(model.title)
        // The sidebar's header names the branches; the toolbar repeats them only while it's hidden.
        .navigationSubtitle(columnVisibility == .detailOnly ? model.subtitle : "")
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
                isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .help(isInspectorPresented ? "Hide the thread" : "Show the thread")
        }
    }
}

#Preview {
    let model = DiffScreenModel(git: PreviewGitService())
    model.open(URL(fileURLWithPath: "/tmp/orbit"))
    return DiffScreen(model: model)
        .frame(width: 1200, height: 760)
}
