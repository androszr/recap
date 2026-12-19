import SwiftUI

enum MotionKind: CaseIterable {
    case press, appear, stateChange, scroll
}

enum Motion {
    /// Springs normally; a short fade, or nothing for press and scroll, under Reduce Motion.
    static func animation(for kind: MotionKind, reduceMotion: Bool) -> Animation? {
        if reduceMotion {
            switch kind {
            case .scroll, .press: return nil
            case .appear, .stateChange: return .easeInOut(duration: 0.2)
            }
        }
        switch kind {
        case .press: return .spring(duration: 0.25, bounce: 0.35)
        case .appear: return .spring(duration: 0.4, bounce: 0.2)
        case .stateChange: return .spring(duration: 0.45, bounce: 0.25)
        case .scroll: return .linear(duration: 1.0 / 15.0)
        }
    }
}

struct MotionPolicy: Equatable {
    let allowsScale: Bool
    let allowsScroll: Bool
    let allowsSymbolBounce: Bool

    init(reduceMotion: Bool) {
        allowsScale = !reduceMotion
        allowsScroll = !reduceMotion
        allowsSymbolBounce = !reduceMotion
    }
}

private struct RecapAnimationModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: MotionKind
    let value: V

    func body(content: Content) -> some View {
        content.animation(Motion.animation(for: kind, reduceMotion: reduceMotion), value: value)
    }
}

extension View {
    func recapAnimation<V: Equatable>(_ kind: MotionKind, value: V) -> some View {
        modifier(RecapAnimationModifier(kind: kind, value: value))
    }
}
