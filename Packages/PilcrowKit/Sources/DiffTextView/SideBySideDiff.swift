import DiffModel
import Highlighting
import SwiftUI

/// The side-by-side diff of one file, for SwiftUI.
///
/// The reviewer's selection comes in as a value and changes go out through `onSelect`. While there
/// is one, `accessory`, such as an ask box, floats next to it inside the diff and scrolls with it.
public struct SideBySideDiff<Accessory: View>: NSViewRepresentable {
    private let document: SideBySideDocument
    private let highlights: DiffHighlights?
    private let selection: DiffSelection?
    private let onSelect: (DiffSelection?, _ isDragging: Bool) -> Void
    private let accessoryPlacement: DiffAccessoryPlacement?
    private let accessory: Accessory

    /// - Parameters:
    ///   - highlights: The document's syntax colours, if they're ready.
    ///   - selection: What's selected. A selection the view didn't make itself is shown and scrolled to.
    ///   - onSelect: Called as the reviewer selects, with whether they are still dragging.
    ///   - accessoryPlacement: Where `accessory` goes, or `nil` to show none.
    public init(
        document: SideBySideDocument,
        highlights: DiffHighlights? = nil,
        selection: DiffSelection?,
        onSelect: @escaping (DiffSelection?, _ isDragging: Bool) -> Void,
        accessoryPlacement: DiffAccessoryPlacement?,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.document = document
        self.highlights = highlights
        self.selection = selection
        self.onSelect = onSelect
        self.accessoryPlacement = accessoryPlacement
        self.accessory = accessory()
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context _: Context) -> DiffScrollView {
        DiffScrollView()
    }

    public func updateNSView(_ scrollView: DiffScrollView, context: Context) {
        scrollView.show(document)
        let diffView = scrollView.diffView
        diffView.highlights = highlights?.fileID == document.file.id ? highlights : nil
        diffView.onSelectionChange = onSelect
        // A selection from outside, such as a thread's lines, is shown and scrolled to; one for
        // lines this document doesn't have is ignored.
        let incoming = selection.flatMap { $0.end.line < document.file.lines.count ? $0 : nil }
        if incoming != diffView.selection, !diffView.isDragging {
            if let incoming { diffView.reveal(incoming) } else { diffView.selection = nil }
        }

        if let accessoryPlacement {
            let host = context.coordinator.host(for: accessory)
            diffView.setAccessory(host, placement: accessoryPlacement)
        } else {
            context.coordinator.dropHost()
            diffView.setAccessory(nil, placement: .belowSelection)
        }
    }

    public final class Coordinator {
        private var hostingView: AccessoryHostingView<Accessory>?

        func host(for accessory: Accessory) -> AccessoryHostingView<Accessory> {
            if let hostingView {
                hostingView.rootView = accessory
                return hostingView
            }
            let view = AccessoryHostingView(rootView: accessory)
            hostingView = view
            return view
        }

        func dropHost() {
            hostingView = nil
        }
    }
}

extension SideBySideDiff where Accessory == EmptyView {
    /// A diff with no selection shared and nothing shown beside it.
    public init(document: SideBySideDocument) {
        self.init(
            document: document, selection: nil, onSelect: { _, _ in }, accessoryPlacement: nil,
            accessory: { EmptyView() })
    }
}

/// Hosts the accessory and asks the diff to place it again whenever its size changes.
public final class AccessoryHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = [.intrinsicContentSize]
    }

    @available(*, unavailable)
    @MainActor required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override public func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        superview?.needsLayout = true
    }
}
