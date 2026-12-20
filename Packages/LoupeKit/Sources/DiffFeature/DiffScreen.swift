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
/// into the space.
public struct DiffScreen: View {
    static let sidebarWidth: CGFloat = 250
    static let threadWidth: CGFloat = 300

    private let model: DiffScreenModel
    @State private var isSidebarVisible = true
    @State private var isInspectorPresented = true
    @State private var isImporterPresented = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: DiffScreenModel) {
        self.model = model
    }

    public var body: some View {
        HStack(spacing: 0) {
            if isSidebarVisible {
                FileSidebar(model: model, openRepository: { isImporterPresented = true })
                    .frame(width: Self.sidebarWidth)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            DiffDetail(model: model, openRepository: { isImporterPresented = true })
                .frame(maxWidth: .infinity)
            if isInspectorPresented {
                ThreadInspector()
                    .frame(width: Self.threadWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(LunarBackground())
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: isSidebarVisible)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: isInspectorPresented)
        .navigationTitle(model.title)
        // The sidebar's header names the repository and branches; the toolbar repeats them only while it's hidden.
        .navigationSubtitle(isSidebarVisible ? "" : model.subtitle)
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
                isSidebarVisible.toggle()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .help(isSidebarVisible ? "Hide the files" : "Show the files")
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
