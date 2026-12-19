import SwiftUI
import UIKit

/// System semantic colours, so Dark Mode is automatic. Red is kept for recording alone.
enum RecapColor {
    /// Red for the record button and recording glyphs: white on it reaches 3:1 in every look.
    static let recording = adaptive(light: 0xFF3B30, dark: 0xFF453A, lightHigh: 0xD70015, darkHigh: 0xE5332A)
    static let accent = Color.indigo
    static let textPrimary = Color.primary
    /// Secondary text: dark enough (4.5:1 or better) on both surfaces in light, dark and increased contrast.
    static let textSecondary = adaptive(light: 0x5C5C60, dark: 0xAEAEB2, lightHigh: 0x3C3C40, darkHigh: 0xD1D1D6)
    /// Indigo for small text such as chip words.
    static let accentText = adaptive(light: 0x4B49C4, dark: 0x8C8AFF, lightHigh: 0x38379A, darkHigh: 0xA3A1FF)
    /// Orange for text (the failed chip): the system orange is too light for small text on white.
    static let warningText = adaptive(light: 0x9A4A00, dark: 0xFF9F0A, lightHigh: 0x7A3A00, darkHigh: 0xFFB340)
    /// Red for small text; the plain red stays for glyphs and the record button.
    static let recordingText = adaptive(light: 0xB3261E, dark: 0xFF6961, lightHigh: 0x96140E, darkHigh: 0xFF8A84)
    static let surface = Color(.systemBackground)
    static let groupedSurface = Color(.systemGroupedBackground)
    static let separator = Color(.separator)
    /// An edge that stays visible on a solid or increased-contrast surface.
    static let strongSeparator = Color(.opaqueSeparator)

    /// A faint wash of the given tint behind a chip.
    static func chipFill(for tint: Color) -> Color { tint.opacity(0.15) }

    /// A colour with a value per appearance and per Increase Contrast, as 0xRRGGBB.
    static func adaptive(light: UInt32, dark: UInt32, lightHigh: UInt32, darkHigh: UInt32) -> Color {
        Color(uiColor: uiColor(light: light, dark: dark, lightHigh: lightHigh, darkHigh: darkHigh))
    }

    static func uiColor(light: UInt32, dark: UInt32, lightHigh: UInt32, darkHigh: UInt32) -> UIColor {
        UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let high = traits.accessibilityContrast == .high
            let value = isDark ? (high ? darkHigh : dark) : (high ? lightHigh : light)
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
    }
}
