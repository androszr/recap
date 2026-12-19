import SwiftUI
import UIKit

/// System semantic colours, so Dark Mode is automatic. Red is kept for recording alone; dark green is the one
/// colour for "do this" (continue, resume, send), set as the app's tint.
enum RecapColor {
    static let recording = Color.red
    /// Dark green, a little lifted in Dark Mode. Both variants keep white text above 4.5:1
    /// (#1F6B45 about 6.5:1, #267D4D about 5:1).
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? rgb(0x267D4D) : rgb(0x1F6B45)
    })
    /// The recording screen's low-glare stage: a very dark green, the same in light and dark.
    static let stage = Color(uiColor: rgb(0x0C1A13))
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary
    static let surface = Color(.systemBackground)
    static let groupedSurface = Color(.systemGroupedBackground)
    /// A solid card on the grouped background: content stays solid, glass floats above it.
    static let card = Color(.secondarySystemGroupedBackground)
    static let separator = Color(.separator)

    /// A faint wash of the given tint behind a chip.
    static func chipFill(for tint: Color) -> Color { tint.opacity(0.15) }

    nonisolated private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}
