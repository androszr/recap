import SwiftUI

/// What moves, decided once from Reduce Motion. Pure: every screen asks this and nothing else.
struct MotionPolicy: Equatable {
    enum ScreenTransition: Equatable { case matchedGeometry, crossfade }

    let allowsScale: Bool
    let allowsScroll: Bool
    let allowsSymbolBounce: Bool
    /// Hero button to Stop button: fly with the shared geometry, or fade.
    let transition: ScreenTransition
    /// The waveform bars glide between samples; with Reduce Motion they still update, without animation.
    let allowsWaveformAnimation: Bool

    init(reduceMotion: Bool) {
        allowsScale = !reduceMotion
        allowsScroll = !reduceMotion
        allowsSymbolBounce = !reduceMotion
        transition = reduceMotion ? .crossfade : .matchedGeometry
        allowsWaveformAnimation = !reduceMotion
    }

    /// Symbol effects (bounce, pulse) run only when motion is allowed.
    var allowsSymbolEffects: Bool { allowsSymbolBounce }

    /// A spring normally, a 0.2 s ease under Reduce Motion.
    func stateChange() -> Animation? {
        Motion.animation(for: .stateChange, reduceMotion: !allowsScale)
    }
}
