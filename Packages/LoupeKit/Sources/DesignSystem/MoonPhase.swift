import SwiftUI

/// A small moon showing how much of something is done: new at zero, half at one half, full at one.
///
/// Used for a file's review state and for progress, in place of a checkmark or a bar.
public struct MoonPhase: View {
    /// How much of the moon is lit, from 0 to 1.
    let fraction: Double

    public init(_ fraction: Double) {
        self.fraction = min(max(fraction, 0), 1)
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(Color(nsColor: Palette.moonShade))
            LitPart(fraction: fraction)
                .fill(Color(nsColor: Palette.moonLight))
            Circle()
                .strokeBorder(Color(nsColor: Palette.tertiaryText), lineWidth: 0.75)
        }
        .accessibilityHidden(true)
    }
}

/// The lit part of a waxing moon: the right half, with the terminator bulging left past halfway.
nonisolated struct LitPart: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        guard fraction < 1 else {
            return Path(
                ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }

        // The terminator is half an ellipse whose width shrinks to nothing at half and grows again.
        let terminatorWidth = radius * abs(1 - 2 * fraction)
        let bulgesLeft = fraction > 0.5
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addArc(
            center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        let steps = 24
        for step in 0...steps {
            let angle = Double.pi / 2 - Double.pi * Double(step) / Double(steps)
            let offset = terminatorWidth * cos(angle)
            let x = bulgesLeft ? center.x - offset : center.x + offset
            path.addLine(to: CGPoint(x: x, y: center.y + radius * sin(angle)))
        }
        path.closeSubpath()
        return path
    }
}

#Preview {
    HStack {
        ForEach([0, 0.25, 0.5, 0.75, 1], id: \.self) { MoonPhase($0).frame(width: 24, height: 24) }
    }
    .padding()
}
