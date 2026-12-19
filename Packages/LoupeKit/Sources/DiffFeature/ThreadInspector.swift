import DesignSystem
import SwiftUI

/// The right column, where questions and agent answers about a selection will appear.
struct ThreadInspector: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text("No Thread Yet")
            } icon: {
                // The sun: the agent is ready. It becomes an eclipse while the agent works.
                AgentStatusGlyph(.ready)
                    .frame(width: 32, height: 32)
            }
        } description: {
            Text("Select lines in the diff to ask about them or request a change.")
        }
    }
}
