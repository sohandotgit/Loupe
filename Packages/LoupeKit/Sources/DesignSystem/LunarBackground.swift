import SwiftUI

/// The window background: the moon's quiet grey ground.
public struct LunarBackground: View {
    public init() {}

    public var body: some View {
        Color(nsColor: Palette.ground)
            .ignoresSafeArea()
    }
}
