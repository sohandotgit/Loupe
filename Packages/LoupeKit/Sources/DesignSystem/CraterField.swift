import SwiftUI

/// The edge of a large moon rising behind the bottom of the sidebar, with a few small craters on it.
///
/// It's the only texture in the app, so it stays low and faint: one soft curve that reads as a
/// horizon, and craters drawn only by their light, a shadowed crescent inside and a lit rim outside.
/// Nothing is random and nothing animates, so SwiftUI draws the canvas again only when its size changes.
public struct CraterField: View {
    /// A crater on the moon, placed as a fraction of the field's width and points above its bottom.
    struct Crater {
        let x: CGFloat
        let y: CGFloat
        let diameter: CGFloat
    }

    static let craters: [Crater] = [
        Crater(x: 0.52, y: 54, diameter: 22),
        Crater(x: 0.8, y: 30, diameter: 12),
        Crater(x: 0.3, y: 20, diameter: 8),
        Crater(x: 0.66, y: 70, diameter: 6),
        Crater(x: 0.12, y: 44, diameter: 5),
    ]

    /// How far the moon rises into the field, in points.
    static let rise: CGFloat = 96

    public init() {}

    public var body: some View {
        Canvas { context, size in
            Self.draw(in: &context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(in context: inout GraphicsContext, size: CGSize) {
        // Wide enough that the curve stays gentle however wide the sidebar is.
        let radius = max(360, size.width * 1.4)
        let center = CGPoint(x: size.width * 0.62, y: size.height + radius - rise)
        let disc = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let moon = Path(ellipseIn: disc)
        let limb = Color(nsColor: Palette.moonLimb)

        // The surface, brightest at the horizon and fading into the ground below.
        context.fill(
            moon,
            with: .linearGradient(
                Gradient(colors: [limb, limb.opacity(0)]),
                startPoint: CGPoint(x: center.x, y: disc.minY),
                endPoint: CGPoint(x: center.x, y: disc.minY + rise * 1.15)))
        // The horizon line, lit in the middle and fading towards both edges.
        context.stroke(
            moon,
            with: .linearGradient(
                Gradient(colors: [.clear, Color(nsColor: Palette.craterRim), .clear]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: 0)),
            lineWidth: 1)

        var surface = context
        surface.clip(to: moon)
        for crater in craters {
            drawCrater(crater, in: &surface, size: size)
        }
    }

    /// A crater lit from the upper left: a shadowed crescent inside, a lit crescent on the lower right rim.
    private static func drawCrater(_ crater: Crater, in context: inout GraphicsContext, size: CGSize) {
        let radius = crater.diameter / 2
        let rect = CGRect(
            x: size.width * crater.x - radius, y: size.height - crater.y - radius,
            width: crater.diameter, height: crater.diameter)
        let circle = Path(ellipseIn: rect)

        var shade = context
        shade.clip(to: circle)
        shade.clip(to: Path(ellipseIn: rect.offsetBy(dx: radius * 0.18, dy: radius * 0.22)), options: .inverse)
        shade.fill(circle, with: .color(Color(nsColor: Palette.craterShadow)))

        var light = context
        let rim = max(0.75, radius * 0.08)
        let outer = rect.insetBy(dx: -rim, dy: -rim)
        light.clip(to: Path(ellipseIn: outer))
        light.clip(to: circle, options: .inverse)
        light.fill(
            Path(ellipseIn: outer),
            with: .linearGradient(
                Gradient(colors: [.clear, Color(nsColor: Palette.craterRim)]),
                startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
    }
}

#Preview {
    CraterField()
        .frame(width: 260, height: 160)
        .background(LunarBackground())
}
