import SwiftUI

/// The window background: a faint horizon at the top fading into night.
///
/// Space as atmosphere, nothing more.
public struct HorizonBackground: View {
    public init() {}

    public var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color(nsColor: Palette.horizon), location: 0),
                .init(color: Color(nsColor: Palette.night), location: 0.3),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
