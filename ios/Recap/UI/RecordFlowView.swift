import SwiftUI
import UIKit

/// Owns the one namespace: the record button grows into the recording screen and Stop shrinks it back.
/// Under Reduce Motion the two cross-fade instead.
struct RecordFlowView: View {
    let store: RecordingStore
    let recoveredCount: Int

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The message the person closed; in memory only, cleared by the next start.
    @State private var dismissed: RecordingScreenModel.Banner?
    /// Set by the first start after launch, so the rescue message does not come back after every recording.
    @State private var recordedSinceLaunch = false
    /// Counts recordings since launch; in memory only. Keys the live waveform so each recording starts empty.
    @State private var recordingNumber = 0

    private var hint: Binding<LanguageHint> {
        Binding(get: { store.languageHint }, set: { store.setLanguageHint($0) })
    }

    private func model(at date: Date) -> RecordingScreenModel {
        RecordingScreenModel(
            state: store.state,
            elapsed: store.elapsed(at: date),
            languageHint: store.languageHint,
            error: store.error,
            recoveredCount: recoveredCount,
            lowSpaceStopped: store.stoppedForLowSpace,
            recordedSinceLaunch: recordedSinceLaunch,
            dismissedBanner: dismissed,
            recordingNumber: recordingNumber)
    }

    var body: some View {
        let current = model(at: .now)
        let style = RecordingScreenModel.transition(reduceMotion: reduceMotion)
        let animation: Animation = style == .crossFade
            ? .easeInOut(duration: 0.2)
            : .spring(duration: 0.45, bounce: 0.15)

        // One glass container for both screens, so the dock morphs between them.
        GlassEffectContainer(spacing: Space.xs) {
        ZStack {
            if current.showsRecordingScreen {
                RecordingView(
                    model: { model(at: $0) },
                    level: { store.level },
                    languageHint: hint,
                    namespace: namespace,
                    matchesGeometry: style == .matchedGeometry,
                    onPause: { Task { await store.pause() } },
                    onResume: { Task { await store.resume() } },
                    onStop: { Task { await store.stop(reason: .user) } })
                    .transition(.opacity)
            } else {
                RecordEntryView(
                    model: current,
                    languageHint: hint,
                    namespace: namespace,
                    matchesGeometry: style == .matchedGeometry,
                    onRecord: { Task { await store.start(source: .appButton) } },
                    onDismissBanner: { dismissed = current.banner })
                    .transition(.opacity)
            }
        }
        }
        .animation(animation, value: current.showsRecordingScreen)
        .onChange(of: store.state) { old, new in
            if RecordingScreenModel.startsNewRecording(from: old, to: new) {
                dismissed = nil; recordedSinceLaunch = true; recordingNumber += 1
            }
            if let words = StateAnnouncement.words(from: old, to: new) {
                UIAccessibility.post(notification: .announcement, argument: words)
            }
        }
        .sensoryFeedback(trigger: RecordingScreenModel.Signal(state: store.state, error: store.error)) { old, new in
            RecordingScreenModel.cue(from: old, to: new)?.feedback
        }
    }
}

extension RecordingScreenModel.HapticCue {
    var feedback: SensoryFeedback {
        switch self {
        case .start: .start
        case .pause, .resume: .impact(weight: .medium)
        case .stop: .stop
        case .warning: .warning
        }
    }
}
