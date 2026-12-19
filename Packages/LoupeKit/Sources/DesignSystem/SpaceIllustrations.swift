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

/// The welcome screen: Loupe's moon among a few stars.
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
            context.fill(sparkle(14, 22.5, 4.5), with: .color(star))
            context.fill(sparkle(104, 15.3, 3.3), with: .color(star))
            for (x, y, radius) in [(98.0, 54.0, 1.2), (24.0, 58.0, 1.0), (36.0, 8.0, 0.9)] {
                context.fill(disc(x, y, radius), with: .color(star))
            }
        }
    }
}

/// Nothing left to review: a black hole with its lensed ring.
public struct BlackHole: View {
    public init() {}

    public var body: some View {
        DesignCanvas(width: 96, height: 64) { context in
            let ring = Color(nsColor: Palette.accent)
            let disk = Path(ellipseIn: CGRect(x: 8, y: 24, width: 80, height: 16))
            context.stroke(disk, with: .color(ring), lineWidth: 1.4)
            context.stroke(disc(48, 32, 16), with: .color(ring.opacity(0.55)), lineWidth: 2.2)
            context.fill(disc(48, 32, 14), with: .color(Color(nsColor: Palette.blackHole)))
            // The near half of the disk passes in front of the hole.
            var front = Path()
            front.addArc(
                center: CGPoint(x: 48, y: 32), radius: 1, startAngle: .zero, endAngle: .degrees(180), clockwise: false,
                transform: CGAffineTransform(translationX: 48, y: 32).scaledBy(x: 40, y: 8)
                    .translatedBy(x: -48, y: -32))
            context.stroke(front, with: .color(ring), lineWidth: 1.4)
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
            let crater = Color(nsColor: Palette.moonCrater)
            context.fill(disc(34, 28, 4), with: .color(crater))
            context.fill(disc(48, 38, 3), with: .color(crater))
            context.fill(disc(50, 24, 1.8), with: .color(crater))
            var trail = Path()
            trail.move(to: CGPoint(x: 6, y: 12))
            trail.addLine(to: CGPoint(x: 16, y: 19))
            trail.move(to: CGPoint(x: 4, y: 22))
            trail.addLine(to: CGPoint(x: 12, y: 26))
            context.stroke(
                trail, with: .color(Color(nsColor: Palette.separator)),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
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
                    let sun = Color(nsColor: Palette.sun)
                    context.fill(disc(8, 8, 3.4), with: .color(sun))
                    var rays = Path()
                    for index in 0..<8 {
                        let angle = Double(index) * .pi / 4
                        rays.move(to: CGPoint(x: 8 + 5.6 * cos(angle), y: 8 + 5.6 * sin(angle)))
                        rays.addLine(to: CGPoint(x: 8 + 7 * cos(angle), y: 8 + 7 * sin(angle)))
                    }
                    context.stroke(rays, with: .color(sun), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                case .working:
                    let opacity = reduceMotion ? 0.8 : 0.55 + 0.45 * breath
                    context.stroke(
                        disc(8, 8, 6.6), with: .color(Color(nsColor: Palette.sun).opacity(opacity)), lineWidth: 1.4)
                    context.fill(disc(8, 8, 5), with: .color(Color(nsColor: Palette.eclipse)))
                case .done:
                    context.fill(disc(8, 8, 6), with: .color(Color(nsColor: Palette.moonLight)))
                    context.stroke(disc(8, 8, 6), with: .color(Color(nsColor: Palette.tertiaryText)), lineWidth: 0.8)
                    context.fill(disc(6, 6.5, 1.4), with: .color(Color(nsColor: Palette.moonCrater)))
                    context.fill(disc(10, 10, 1), with: .color(Color(nsColor: Palette.moonCrater)))
                }
            }
        }
    }
}

/// A faint glow of hydrogen gas at the top of a conversation. Drawn once, well under ten percent.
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
