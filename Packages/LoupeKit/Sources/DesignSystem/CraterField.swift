import SwiftUI

/// A few soft craters pressed into the ground, drawn once behind the sidebar's lower edge.
///
/// It's the only texture in the app, so it stays small and faint. The craters are fixed, not random,
/// so the window looks the same every time, and nothing animates: SwiftUI draws the canvas again only
/// when its size changes.
public struct CraterField: View {
    /// A crater's centre and diameter, in points from the field's bottom-leading corner.
    struct Crater {
        let x: CGFloat
        let y: CGFloat
        let diameter: CGFloat
    }

    static let craters: [Crater] = [
        Crater(x: 78, y: 92, diameter: 120),
        Crater(x: 177, y: 32, diameter: 54),
        Crater(x: 110, y: 196, diameter: 28),
        Crater(x: 205, y: 112, diameter: 18),
        Crater(x: 47, y: 18, diameter: 14),
    ]

    public init() {}

    public var body: some View {
        Canvas { context, size in
            for crater in Self.craters {
                Self.draw(crater, in: &context, height: size.height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ crater: Crater, in context: inout GraphicsContext, height: CGFloat) {
        let radius = crater.diameter / 2
        let rect = CGRect(
            x: crater.x - radius, y: height - crater.y - radius, width: crater.diameter, height: crater.diameter)
        let circle = Path(ellipseIn: rect)
        let shadow = Color(nsColor: Palette.craterShadow)
        let rim = Color(nsColor: Palette.craterRim)

        // The floor: darker towards the upper left, where the sun can't reach.
        context.fill(
            circle,
            with: .radialGradient(
                Gradient(colors: [shadow, shadow.opacity(0.4), .clear]),
                center: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.minY + rect.height * 0.38),
                startRadius: 0,
                endRadius: radius * 1.1))

        // The walls: shadow on the upper left inside, light catching the lower right rim.
        var walls = context
        walls.clip(to: circle)
        walls.stroke(
            Path(ellipseIn: rect.offsetBy(dx: radius * 0.06, dy: radius * 0.08)), with: .color(shadow),
            lineWidth: max(1.5, radius * 0.12))
        walls.stroke(
            Path(ellipseIn: rect.offsetBy(dx: -radius * 0.04, dy: -radius * 0.05)), with: .color(rim),
            lineWidth: max(1, radius * 0.06))
    }
}

#Preview {
    CraterField()
        .frame(width: 260, height: 240)
        .background(LunarBackground())
}
