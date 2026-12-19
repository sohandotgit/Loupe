import SwiftUI

/// The main review screen: file sidebar and side-by-side diff.
public struct DiffScreen: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView(
            "No Repository Open",
            systemImage: "folder",
            description: Text("Open a Git repository to review its changes.")
        )
    }
}

#Preview {
    DiffScreen()
}
