import AppKit
import DesignSystem
import DiffModel

/// A scroll view holding a ``SideBySideDiffView`` that always matches its width.
public final class DiffScrollView: NSScrollView {
    private let diffView = SideBySideDiffView()

    init() {
        super.init(frame: .zero)
        documentView = diffView
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true
        borderType = .noBorder
        drawsBackground = true
        backgroundColor = Palette.surface
        automaticallyAdjustsContentInsets = false
        contentInsets = NSEdgeInsetsZero
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows `document`, scrolling back to the top when it's a different one.
    func show(_ document: SideBySideDocument) {
        guard diffView.document?.id != document.id else { return }
        let isSameFile = diffView.document?.file.id == document.file.id
        diffView.show(document)
        fitDocumentView()
        if !isSameFile {
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
    }

    override public func tile() {
        super.tile()
        fitDocumentView()
    }

    private func fitDocumentView() {
        diffView.fit(width: contentView.bounds.width, minimumHeight: contentView.bounds.height)
    }
}
