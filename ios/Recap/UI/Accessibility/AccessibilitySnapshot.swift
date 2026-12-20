import SwiftUI
import UIKit

/// The four anonymous accessibility settings `app_opened` carries.
struct AccessibilitySnapshot: Equatable {
    let textSize: String
    let voiceOver: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool

    init(dynamicTypeSize: DynamicTypeSize, voiceOver: Bool, reduceMotion: Bool, reduceTransparency: Bool) {
        switch dynamicTypeSize {
        case ..<DynamicTypeSize.xLarge: textSize = "default"
        case ..<DynamicTypeSize.accessibility1: textSize = "large"
        default: textSize = "accessibility"
        }
        self.voiceOver = voiceOver
        self.reduceMotion = reduceMotion
        self.reduceTransparency = reduceTransparency
    }

    var properties: [String: any Sendable] {
        ["text_size": textSize, "voiceover": voiceOver, "reduce_motion": reduceMotion, "reduce_transparency": reduceTransparency]
    }

    /// The live settings of this device, read once at launch.
    @MainActor static var current: AccessibilitySnapshot {
        AccessibilitySnapshot(
            dynamicTypeSize: DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory),
            voiceOver: UIAccessibility.isVoiceOverRunning,
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            reduceTransparency: UIAccessibility.isReduceTransparencyEnabled)
    }
}

private extension DynamicTypeSize {
    init(_ category: UIContentSizeCategory) {
        self = switch category {
        case .extraSmall: .xSmall
        case .small: .small
        case .medium: .medium
        case .large, .unspecified: .large
        case .extraLarge: .xLarge
        case .extraExtraLarge: .xxLarge
        case .extraExtraExtraLarge: .xxxLarge
        case .accessibilityMedium: .accessibility1
        case .accessibilityLarge: .accessibility2
        case .accessibilityExtraLarge: .accessibility3
        case .accessibilityExtraExtraLarge: .accessibility4
        case .accessibilityExtraExtraExtraLarge: .accessibility5
        default: .large
        }
    }
}
