import AppKit
import SwiftUI

/// The Moon colours.
///
/// Each one resolves to the night side in Dark Mode and the day side in Light Mode, so the app
/// follows the system appearance with no code at the call site. The greys are the moon's own:
/// neutral, a touch warm in light, a touch cool in dark.
///
/// Text is never pure white or black, and change tints stay around ten percent so a long diff reads calmly.
public enum Palette {
    // MARK: Surfaces

    /// The window background: the moon's surface, which the craters are pressed into.
    public static let ground = dynamic(dark: 0x1818_1BFF, light: 0xEEED_EAFF)
    /// The diff card.
    public static let surface = dynamic(dark: 0x1F1F_23FF, light: 0xFBFB_FAFF)
    /// Hairlines between areas.
    public static let separator = dynamic(dark: 0xFFFF_FF12, light: 0x0000_0012)
    /// A faint fill, such as a hunk header or the empty side of a one-sided change.
    public static let well = dynamic(dark: 0xFFFF_FF0A, light: 0x0000_000A)

    // MARK: Text

    public static let text = dynamic(dark: 0xDCDC_E0FF, light: 0x2C2C_30FF)
    public static let secondaryText = dynamic(dark: 0xA4A4_ACFF, light: 0x5F5F_67FF)
    /// Line numbers and quiet labels; still at least 4.5:1 on the surface.
    public static let tertiaryText = dynamic(dark: 0x8B8B_95FF, light: 0x7272_7AFF)

    // MARK: Accents

    /// Earthshine, a pale blue-grey, for selection and focus.
    public static let accent = dynamic(dark: 0xB9C4_D6FF, light: 0x5F6F_86FF)
    /// Sea blue, for added lines.
    public static let addition = dynamic(dark: 0x86B7_C6FF, light: 0x3D82_96FF)
    public static let additionBackground = dynamic(dark: 0x86B7_C61C, light: 0x4F95_A81A)
    /// Dust, for removed lines.
    public static let deletion = dynamic(dark: 0xD3A3_8CFF, light: 0xA969_4BFF)
    public static let deletionBackground = dynamic(dark: 0xD3A3_8C1C, light: 0xC27D_5D1A)

    // MARK: Moon

    /// The sunlit part of a moon mark.
    public static let moonLight = dynamic(dark: 0xC9C9_CFFF, light: 0xD3D2_CCFF)
    /// The dark part of a moon mark, and its outline.
    public static let moonShade = dynamic(dark: 0x2A2A_30FF, light: 0xF7F6_F4FF)
    /// Craters drawn on a moon mark.
    public static let moonCrater = dynamic(dark: 0xA9A9_B1FF, light: 0xB9B8_B1FF)
    /// Stars around the moon on the welcome screen.
    public static let star = dynamic(dark: 0xC9C9_CFFF, light: 0x9A9A_A2FF)
    /// The sun and an eclipse's corona: the agent is ready, or at work.
    public static let sun = dynamic(dark: 0xE3C9_8FFF, light: 0xC9A5_5AFF)
    /// The moon's disc in front of the sun during an eclipse.
    public static let eclipse = dynamic(dark: 0x2A2A_30FF, light: 0x3A3A_40FF)
    /// A black hole's centre.
    public static let blackHole = dynamic(dark: 0x0E0E_10FF, light: 0x2C2C_30FF)
    /// An asteroid's rock.
    public static let rock = dynamic(dark: 0x5A5A_62FF, light: 0xC6C5_BFFF)
    /// Hydrogen gas glowing faintly behind a conversation.
    public static let gas = dynamic(dark: 0x86B7_C612, light: 0x4F95_A80F)
    /// The shadowed inner wall of a crater.
    public static let craterShadow = dynamic(dark: 0x0000_0059, light: 0x0000_0014)
    /// The lit rim of a crater, and the moon's horizon line.
    public static let craterRim = dynamic(dark: 0xFFFF_FF0F, light: 0xFFFF_FFB3)

    /// The lit edge of a large moon rising behind the sidebar.
    public static let moonLimb = dynamic(dark: 0xFFFF_FF0E, light: 0xFFFF_FFA6)

    // MARK: Code

    /// Syntax colours, kept soft so changes stay the loudest thing in a diff.
    ///
    /// Each reads on the card and on the addition and deletion tints. Names, operators and
    /// punctuation keep ``text``.
    public static let syntaxKeyword = dynamic(dark: 0xBAAA_DAFF, light: 0x7859_A4FF)
    public static let syntaxString = dynamic(dark: 0xA8C8_A0FF, light: 0x4B7A_45FF)
    public static let syntaxComment = dynamic(dark: 0x8484_8EFF, light: 0x8686_8EFF)
    public static let syntaxConstant = dynamic(dark: 0xD9B9_8BFF, light: 0x9567_2BFF)
    public static let syntaxType = dynamic(dark: 0x94BF_D7FF, light: 0x3A70_91FF)
    public static let syntaxFunction = dynamic(dark: 0xC6D0_E2FF, light: 0x4A5A_80FF)
    public static let syntaxAttribute = dynamic(dark: 0xD4A4_B9FF, light: 0x984D_6EFF)

    /// Builds a colour from two `0xRRGGBBAA` values that follows the current appearance.
    nonisolated static func dynamic(dark: UInt32, light: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return color(isDark ? dark : light)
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
