import SwiftUI

/// System semantic colours, so Dark Mode is automatic. Red is kept for recording alone.
enum RecapColor {
    static let recording = Color.red
    static let accent = Color.indigo
    static let textPrimary = Color.primary
    static let textSecondary = Color.secondary
    static let surface = Color(.systemBackground)
    static let groupedSurface = Color(.systemGroupedBackground)
    static let separator = Color(.separator)

    /// A faint wash of the given tint behind a chip.
    static func chipFill(for tint: Color) -> Color { tint.opacity(0.15) }
}
