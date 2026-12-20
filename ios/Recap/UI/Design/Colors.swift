import SwiftUI
import UIKit

/// System semantic colours, so Dark Mode is automatic. Red is kept for recording alone; dark green is the one
/// colour for "do this" (continue, resume, send), set as the app's tint.
enum RecapColor {
    /// Red for the record button and recording glyphs: white on it reaches 3:1 in every look.
    static let recording = adaptive(light: 0xFF3B30, dark: 0xFF453A, lightHigh: 0xD70015, darkHigh: 0xE5332A)
    /// Dark green, a little lifted in Dark Mode. Both variants keep white text above 4.5:1
    /// (#1F6B45 about 6.5:1, #267D4D about 5:1).
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? rgb(0x267D4D) : rgb(0x1F6B45)
    })
    /// The recording screen's low-glare stage: a very dark green, the same in light and dark.
    static let stage = Color(uiColor: rgb(0x0C1A13))
    static let textPrimary = Color.primary
    /// Secondary text: dark enough (4.5:1 or better) on both surfaces in light, dark and increased contrast.
    static let textSecondary = adaptive(light: 0x5C5C60, dark: 0xAEAEB2, lightHigh: 0x3C3C40, darkHigh: 0xD1D1D6)
    /// Green for small text such as chip words and links: the fill green is too dark as text on black.
    static let accentText = adaptive(light: 0x1F6B45, dark: 0x3FA26B, lightHigh: 0x175236, darkHigh: 0x4CB87C)
    /// Orange for text (the failed chip): the system orange is too light for small text on white.
    static let warningText = adaptive(light: 0x9A4A00, dark: 0xFF9F0A, lightHigh: 0x7A3A00, darkHigh: 0xFFB340)
    /// Red for small text; the plain red stays for glyphs and the record button.
    static let recordingText = adaptive(light: 0xB3261E, dark: 0xFF6961, lightHigh: 0x96140E, darkHigh: 0xFF8A84)
    static let surface = Color(.systemBackground)
    static let groupedSurface = Color(.systemGroupedBackground)
    /// A solid card on the grouped background: content stays solid, glass floats above it.
    static let card = Color(.secondarySystemGroupedBackground)
    static let separator = Color(.separator)
    /// An edge that stays visible on a solid or increased-contrast surface.
    static let strongSeparator = Color(.opaqueSeparator)

    /// A faint wash of the given tint behind a chip.
    static func chipFill(for tint: Color) -> Color { tint.opacity(0.15) }

    nonisolated private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }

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
