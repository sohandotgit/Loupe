import DiffModel
import SwiftUI

/// The side-by-side diff of one file, for SwiftUI.
public struct SideBySideDiff: NSViewRepresentable {
    private let document: SideBySideDocument

    public init(document: SideBySideDocument) {
        self.document = document
    }

    public func makeNSView(context _: Context) -> DiffScrollView {
        DiffScrollView()
    }

    public func updateNSView(_ scrollView: DiffScrollView, context _: Context) {
        scrollView.show(document)
    }
}
