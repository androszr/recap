import SwiftUI

extension Font {
    static let recapTitle = Font.largeTitle.bold()
    static let recapHeadline = Font.headline
    static let recapBody = Font.body
    static let recapCaption = Font.caption
    static let recapChip = Font.caption.weight(.semibold)
}

/// The hero timer's point size: 64 at the default text size, scaling with Dynamic Type, never above 120.
/// A `DynamicProperty`, so the scaled metric is installed when held as a property of a view.
struct TimerFontSize: DynamicProperty {
    static let base: CGFloat = 64
    static let ceiling: CGFloat = 120

    @ScaledMetric(relativeTo: .largeTitle) private var scaled: CGFloat = TimerFontSize.base

    var points: CGFloat { min(scaled, Self.ceiling) }
    var font: Font { .system(size: points, weight: .semibold, design: .rounded).monospacedDigit() }
}
