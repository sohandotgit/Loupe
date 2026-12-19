import SwiftUI

/// The right column, where questions and agent answers about a selection will appear.
struct ThreadInspector: View {
    var body: some View {
        ContentUnavailableView(
            "No Thread Yet",
            systemImage: "text.bubble",
            description: Text("Select lines in the diff to ask about them or request a change."))
    }
}
