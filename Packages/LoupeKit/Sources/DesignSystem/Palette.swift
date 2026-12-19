import AppKit
import SwiftUI

/// The Quiet Orbit colours.
///
/// Each one resolves to Dusk in Dark Mode and Moon in Light Mode, so the
/// app follows the system appearance with no code at the call site.
///
/// Text is never pure white or black, and change tints stay around ten percent so a long diff reads calmly.
public enum Palette {
    // MARK: Surfaces

    /// The top of the window, where the faint horizon starts.
    public static let horizon = dynamic(dusk: 0x2528_39FF, moon: 0xECEB_F4FF)
    /// The window background below the horizon.
    public static let night = dynamic(dusk: 0x1C1D_26FF, moon: 0xF4F3_F0FF)
    /// The diff card.
    public static let surface = dynamic(dusk: 0x2223_2CFF, moon: 0xFFFF_FFFF)
    /// Hairlines between areas.
    public static let separator = dynamic(dusk: 0xFFFF_FF12, moon: 0x0000_0012)
    /// A faint fill, such as a hunk header or the empty side of a one-sided change.
    public static let well = dynamic(dusk: 0xFFFF_FF08, moon: 0x0000_0008)

    // MARK: Text

    public static let text = dynamic(dusk: 0xD9DA_E3FF, moon: 0x2E2F_38FF)
    public static let secondaryText = dynamic(dusk: 0xA3A5_B4FF, moon: 0x5E60_6DFF)
    /// Line numbers and quiet labels; still at least 4.5:1 on the surface.
    public static let tertiaryText = dynamic(dusk: 0x8B8D_9DFF, moon: 0x7072_7FFF)

    // MARK: Accents

    /// Lavender, for selection and focus.
    public static let accent = dynamic(dusk: 0xA9A6_E0FF, moon: 0x6F69_B8FF)
    /// Sky, for added lines.
    public static let addition = dynamic(dusk: 0x7FB4_C9FF, moon: 0x3F8A_A5FF)
    public static let additionBackground = dynamic(dusk: 0x7FB4_C91C, moon: 0x4F9D_B81A)
    /// Peach, for removed lines.
    public static let deletion = dynamic(dusk: 0xD4A0_89FF, moon: 0xB070_4FFF)
    public static let deletionBackground = dynamic(dusk: 0xD4A0_891C, moon: 0xC980_5F1A)

    /// Builds a colour from two `0xRRGGBBAA` values that follows the current appearance.
    nonisolated static func dynamic(dusk: UInt32, moon: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return color(isDark ? dusk : moon)
        }
    }

    nonisolated private static func color(_ rgba: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((rgba >> 24) & 0xFF) / 255,
            green: CGFloat((rgba >> 16) & 0xFF) / 255,
            blue: CGFloat((rgba >> 8) & 0xFF) / 255,
            alpha: CGFloat(rgba & 0xFF) / 255)
    }
}
