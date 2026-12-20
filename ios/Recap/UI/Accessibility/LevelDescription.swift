import Foundation

/// The microphone level in words, for VoiceOver: silent / quiet / speaking / loud.
enum LevelDescription: Equatable {
    case silent, quiet, speaking, loud

    static let quietThreshold: Float = 0.02
    static let speakingThreshold: Float = 0.15
    static let loudThreshold: Float = 0.6

    /// A level outside 0...1 is clamped; a non-finite one counts as silent.
    init(level: Float) {
        let clean: Float = level.isFinite ? min(max(level, 0), 1) : 0
        switch clean {
        case ..<Self.quietThreshold: self = .silent
        case ..<Self.speakingThreshold: self = .quiet
        case ..<Self.loudThreshold: self = .speaking
        default: self = .loud
        }
    }

    var spoken: String {
        switch self {
        case .silent: String(localized: "silent")
        case .quiet: String(localized: "quiet")
        case .speaking: String(localized: "speaking")
        case .loud: String(localized: "loud")
        }
    }
}
