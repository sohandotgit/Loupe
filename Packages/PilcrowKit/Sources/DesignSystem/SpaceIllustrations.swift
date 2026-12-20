import SwiftUI

// Small space pictures for the app's quiet moments. Each one belongs to a single state, so the
// theme shows up where something happens rather than as decoration. All are drawn on a canvas in
// points within a fixed design box, scaled to the frame they're given.

/// Draws `draw` in a `width` × `height` design box, scaled to fit and centred in the canvas.
private struct DesignCanvas: View {
    let width: CGFloat
    let height: CGFloat
    let draw: (inout GraphicsContext) -> Void

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / width, size.height / height)
            context.translateBy(x: (size.width - width * scale) / 2, y: (size.height - height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(&context)
        }
        .accessibilityHidden(true)
    }
}

private func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

/// A four-pointed sparkle centred on (`x`, `y`).
private func sparkle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
    let waist = radius * 0.28
    var path = Path()
    path.move(to: CGPoint(x: x, y: y - radius))
    path.addLine(to: CGPoint(x: x + waist, y: y - waist))
    path.addLine(to: CGPoint(x: x + radius, y: y))
    path.addLine(to: CGPoint(x: x + waist, y: y + waist))
    path.addLine(to: CGPoint(x: x, y: y + radius))
    path.addLine(to: CGPoint(x: x - waist, y: y + waist))
    path.addLine(to: CGPoint(x: x - radius, y: y))
    path.addLine(to: CGPoint(x: x - waist, y: y - waist))
    path.closeSubpath()
    return path
}

/// The welcome screen: Pilcrow's moon among a few stars.
public struct WelcomeMoon: View {
    public init() {}

    public var body: some View {
        DesignCanvas(width: 120, height: 72) { context in
            let crater = Color(nsColor: Palette.moonCrater)
            let star = Color(nsColor: Palette.star)
            context.fill(disc(60, 38, 22), with: .color(Color(nsColor: Palette.moonLight)))
            context.fill(disc(53, 32, 5), with: .color(crater))
            context.fill(disc(67, 44, 3.6), with: .color(crater))
            context.fill(disc(58, 50, 2), with: .color(crater))
            // A thin night side on the lower right, lit from the upper left like the sidebar's craters.
            var night = context
            night.clip(to: disc(60, 38, 22))
            night.clip(to: disc(58, 36, 22), options: .inverse)
            night.fill(disc(60, 38, 22), with: .color(Color(nsColor: Palette.craterShadow)))
            context.fill(sparkle(14, 22.5, 4.5), with: .color(star))
            context.fill(sparkle(104, 15.3, 3.3), with: .color(star))
            for (x, y, radius) in [(98.0, 54.0, 1.2), (24.0, 58.0, 1.0), (36.0, 8.0, 0.9)] {
                context.fill(disc(x, y, radius), with: .color(star))
            }
        }
    }
}

/// Nothing left to review: a black hole, its photon ring and a thin tilted disk of light.
public struct BlackHole: View {
    public init() {}

    public var body: some View {
        DesignCanvas(width: 96, height: 64) { context in
            let light = Color(nsColor: Palette.accent)
            let center = CGPoint(x: 48, y: 32)
            // The disk, tilted a little and brightest where it passes close to the hole.
            let tilt = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: -0.14)
                .translatedBy(x: -center.x, y: -center.y)
            let diskRect = CGRect(x: 10, y: 26, width: 76, height: 12)
            let diskShading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [.clear, light.opacity(0.9), .clear]),
                startPoint: CGPoint(x: diskRect.minX, y: 0), endPoint: CGPoint(x: diskRect.maxX, y: 0))
            var back = Path()
            back.addArc(
                center: center, radius: 1, startAngle: .degrees(180), endAngle: .zero, clockwise: false,
                transform: tilt.translatedBy(x: center.x, y: center.y).scaledBy(x: 38, y: 6)
                    .translatedBy(x: -center.x, y: -center.y))
            context.stroke(back, with: diskShading, lineWidth: 1)
            // A soft glow of bent light around the hole.
            context.fill(
                disc(center.x, center.y, 22),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: light.opacity(0.35), location: 0.6), .init(color: .clear, location: 1),
                    ]), center: center, startRadius: 0, endRadius: 22))
            context.fill(disc(center.x, center.y, 13), with: .color(Color(nsColor: Palette.blackHole)))
            context.stroke(disc(center.x, center.y, 13.6), with: .color(light.opacity(0.8)), lineWidth: 0.8)
            // The near half of the disk passes in front of the hole.
            var front = Path()
            front.addArc(
                center: center, radius: 1, startAngle: .zero, endAngle: .degrees(180), clockwise: false,
                transform: tilt.translatedBy(x: center.x, y: center.y).scaledBy(x: 38, y: 6)
                    .translatedBy(x: -center.x, y: -center.y))
            context.stroke(front, with: diskShading, lineWidth: 1.4)
        }
    }
}

/// Something went wrong: an asteroid drifting in.
public struct Asteroid: View {
    public init() {}

    public var body: some View {
        DesignCanvas(width: 80, height: 64) { context in
            var rock = Path()
            rock.move(to: CGPoint(x: 22, y: 26))
            rock.addCurve(to: CGPoint(x: 47, y: 14), control1: CGPoint(x: 25, y: 16), control2: CGPoint(x: 36, y: 11))
            rock.addCurve(to: CGPoint(x: 63, y: 33), control1: CGPoint(x: 57, y: 16), control2: CGPoint(x: 64, y: 23))
            rock.addCurve(to: CGPoint(x: 45, y: 51), control1: CGPoint(x: 62, y: 42), control2: CGPoint(x: 56, y: 50))
            rock.addCurve(to: CGPoint(x: 24, y: 43), control1: CGPoint(x: 36, y: 52), control2: CGPoint(x: 28, y: 49))
            rock.addCurve(to: CGPoint(x: 22, y: 26), control1: CGPoint(x: 21, y: 38), control2: CGPoint(x: 20, y: 32))
            context.fill(rock, with: .color(Color(nsColor: Palette.rock)))
            // Craters pressed in, shadowed on the upper left like the moon's.
            let shadow = Color(nsColor: Palette.craterShadow)
            for (x, y, radius) in [(34.0, 28.0, 4.0), (48.0, 38.0, 3.0), (50.0, 24.0, 1.8)] {
                var crater = context
                crater.clip(to: disc(x, y, radius))
                crater.clip(to: disc(x + radius * 0.25, y + radius * 0.3, radius), options: .inverse)
                crater.fill(disc(x, y, radius), with: .color(shadow))
            }
            // Its night side, away from the light.
            var night = context
            night.clip(to: rock)
            night.clip(to: rock.offsetBy(dx: -3, dy: -3), options: .inverse)
            night.fill(rock, with: .color(shadow))
            // A short trail behind it, fading out.
            var trail = Path()
            for (start, end) in [
                (CGPoint(x: 2, y: 6), CGPoint(x: 18, y: 18)), (CGPoint(x: 6, y: 20), CGPoint(x: 16, y: 26)),
                (CGPoint(x: 12, y: 2), CGPoint(x: 26, y: 13)),
            ] {
                trail.move(to: start)
                trail.addLine(to: end)
            }
            context.stroke(
                trail,
                with: .linearGradient(
                    Gradient(colors: [.clear, Color(nsColor: Palette.tertiaryText).opacity(0.7)]),
                    startPoint: CGPoint(x: 2, y: 2), endPoint: CGPoint(x: 22, y: 20)),
                style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }
}

/// Reading a repository: a small moon orbiting.
///
/// It turns once every 2.4 seconds while on screen, and sits still with Reduce Motion on.
public struct OrbitIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            let turn = reduceMotion ? 0.15 : seconds.truncatingRemainder(dividingBy: 2.4) / 2.4
            DesignCanvas(width: 80, height: 80) { context in
                context.stroke(disc(40, 40, 26), with: .color(Color(nsColor: Palette.separator)), lineWidth: 1)
                context.fill(disc(40, 40, 7), with: .color(Color(nsColor: Palette.moonLight)))
                context.fill(disc(38, 38, 1.6), with: .color(Color(nsColor: Palette.moonCrater)))
                // A hairline edge so the moon holds up on the light ground.
                context.stroke(
                    disc(40, 40, 7), with: .color(Color(nsColor: Palette.tertiaryText).opacity(0.5)), lineWidth: 0.6)
                let angle = turn * 2 * .pi - .pi / 2
                context.fill(
                    disc(40 + 26 * cos(angle), 40 + 26 * sin(angle), 3.2),
                    with: .color(Color(nsColor: Palette.secondaryText)))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

/// An agent's state as the sun and moon: ready is the sun, at work is an eclipse whose corona breathes,
/// and done is the full moon left behind.
public struct AgentStatusGlyph: View {
    public enum State: Sendable {
        case ready
        case working
        case done
    }

    let state: State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ state: State) {
        self.state = state
    }

    public var body: some View {
        TimelineView(.animation(paused: state != .working || reduceMotion)) { timeline in
            let breath = (sin(timeline.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.8) + 1) / 2
            DesignCanvas(width: 16, height: 16) { context in
                switch state {
                case .ready:
                    // A small sun in a soft corona, rather than a drawn ring of rays.
                    let sun = Color(nsColor: Palette.sun)
                    context.fill(
                        disc(8, 8, 8),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: sun.opacity(0.35), location: 0.35), .init(color: .clear, location: 1),
                            ]), center: CGPoint(x: 8, y: 8), startRadius: 0, endRadius: 8))
                    context.fill(disc(8, 8, 3.2), with: .color(sun))
                case .working:
                    // The corona is a soft glow that breathes, with a thin bright edge at the moon's limb.
                    let opacity = reduceMotion ? 0.8 : 0.55 + 0.45 * breath
                    let sun = Color(nsColor: Palette.sun)
                    context.fill(
                        disc(8, 8, 8),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: sun.opacity(0.5 * opacity), location: 0.55),
                                .init(color: .clear, location: 1),
                            ]), center: CGPoint(x: 8, y: 8), startRadius: 0, endRadius: 8))
                    context.stroke(disc(8, 8, 5.2), with: .color(sun.opacity(opacity)), lineWidth: 0.6)
                    context.fill(disc(8, 8, 5), with: .color(Color(nsColor: Palette.eclipse)))
                case .done:
                    context.fill(disc(8, 8, 6), with: .color(Color(nsColor: Palette.moonLight)))
                    context.stroke(
                        disc(8, 8, 6), with: .color(Color(nsColor: Palette.tertiaryText).opacity(0.5)), lineWidth: 0.6)
                    context.fill(disc(6, 6.5, 1.4), with: .color(Color(nsColor: Palette.moonCrater)))
                    context.fill(disc(10, 10, 1), with: .color(Color(nsColor: Palette.moonCrater)))
                }
            }
        }
    }
}

/// A faint glow of hydrogen gas at the top of a conversation.
///
/// Drawn once, well under ten percent.
public struct HydrogenCloud: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            let gas = Color(nsColor: Palette.gas)
            let accent = Color(nsColor: Palette.accent).opacity(0.07)
            let width = size.width
            let height = size.height
            for (rect, color) in [
                (CGRect(x: -width * 0.2, y: -height * 0.35, width: width * 1.1, height: height * 0.9), gas),
                (CGRect(x: width * 0.4, y: -height * 0.25, width: width * 0.8, height: height * 0.7), accent),
            ] {
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(colors: [color, .clear]), center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                        endRadius: max(rect.width, rect.height) / 2))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: 32) {
        WelcomeMoon().frame(width: 120, height: 72)
        BlackHole().frame(width: 96, height: 64)
        Asteroid().frame(width: 80, height: 64)
        OrbitIndicator().frame(width: 80, height: 80)
        AgentStatusGlyph(.ready).frame(width: 16, height: 16)
        AgentStatusGlyph(.working).frame(width: 16, height: 16)
        AgentStatusGlyph(.done).frame(width: 16, height: 16)
    }
    .padding(40)
    .background(HydrogenCloud())
}
