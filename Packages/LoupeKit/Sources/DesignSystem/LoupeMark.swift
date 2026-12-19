import SwiftUI

/// Loupe's mark: a full moon with a few craters.
public struct LoupeMark: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
                Path(
                    ellipseIn: CGRect(
                        x: origin.x + (x - radius) * side, y: origin.y + (y - radius) * side,
                        width: radius * 2 * side, height: radius * 2 * side))
            }
            context.fill(circle(0.5, 0.5, 0.5), with: .color(Color(nsColor: Palette.moonLight)))
            let crater = Color(nsColor: Palette.moonCrater)
            for (x, y, radius) in [(0.35, 0.38, 0.12), (0.64, 0.6, 0.085), (0.46, 0.72, 0.05), (0.66, 0.3, 0.04)] {
                context.fill(circle(x, y, radius), with: .color(crater))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    LoupeMark()
        .frame(width: 64, height: 64)
        .padding()
}
