import SwiftUI

/// The recording screen: a scrolling, once-a-half-second-refreshed wrapper around `RecordingContent`.
struct RecordingView: View {
    let model: (Date) -> RecordingScreenModel
    let level: () -> Float
    @Binding var languageHint: LanguageHint
    let namespace: Namespace.ID
    let matchesGeometry: Bool
    let onPause: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void

    var body: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                RecordingContent(
                    current: model(context.date), level: level, languageHint: $languageHint,
                    namespace: namespace, matchesGeometry: matchesGeometry,
                    onPause: onPause, onResume: onResume, onStop: onStop)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RecapColor.surface.ignoresSafeArea())
        .onAppear { Analytics.track("screen_viewed", ["screen": "recording"]) }
    }
}

/// Everything the recording screen shows, with no scroll view or timeline so a screen check can render it.
/// Layout only: every decision comes from `RecordingScreenModel`.
struct RecordingContent: View {
    let current: RecordingScreenModel
    let level: () -> Float
    @Binding var languageHint: LanguageHint
    let namespace: Namespace.ID
    let matchesGeometry: Bool
    let onPause: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Space.xl) {
            if let banner = current.banner {
                BannerCard(banner: banner, onAction: onResume)
                    .transition(.opacity)
            }
            VStack(spacing: Space.s) {
                Text(statusTitle)
                    .font(.recapChip)
                    .foregroundStyle(RecapColor.textSecondary)
                DurationText(seconds: Int(max(current.elapsed, 0)))
                    .foregroundStyle(RecapColor.textPrimary)
                    .accessibilityLabel(current.timerAccessibilityLabel)
                    .accessibilitySortPriority(4)
            }
            controls
            Text(RecordingScreenModel.consentLine)
                .font(.recapBody)
                .foregroundStyle(RecapColor.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilitySortPriority(0)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xl)
        .frame(maxWidth: .infinity)
    }

    private var statusTitle: String {
        switch current.phase {
        case .paused: "Paused"
        case .interrupted: "Paused by a call"
        case .finishing: "Saving"
        default: "Recording"
        }
    }

    @ViewBuilder
    private var controls: some View {
        VStack(spacing: Space.xl) {
            LiveWaveform(level: level, isLive: current.phase == .recording)
                .accessibilityHidden(true)

            LanguagePill(selection: $languageHint)
                .disabled(!current.pillEnabled)
                .accessibilitySortPriority(3)

            primary(current)
                .accessibilitySortPriority(2)

            VStack(spacing: Space.xs) {
                stopButton
                    .disabled(current.phase == .finishing)
                Text("Stop")
                    .font(.recapChip)
                    .foregroundStyle(RecapColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .accessibilitySortPriority(1)
        }
    }

    /// The matched element: the same id as the hero button on the entry, so the system animates between them.
    @ViewBuilder
    private var stopButton: some View {
        let button = RecordButton(mode: .recording, action: onStop)
        if matchesGeometry {
            button
                .matchedGeometryEffect(id: "record", in: namespace)
                .glassEffectID("record", in: namespace)
        } else {
            button
        }
    }

    @ViewBuilder
    private func primary(_ current: RecordingScreenModel) -> some View {
        let isResume = current.primaryControl == .resume
        Button(action: isResume ? onResume : onPause) {
            Label(isResume ? "Resume" : "Pause", systemImage: isResume ? "play.fill" : "pause.fill")
                .font(.recapBody.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity, minHeight: Metric.minTapTarget)
        }
        .recapGlassButton()
        .controlSize(.large)
        .disabled(current.phase == .finishing)
        .symbolEffect(.bounce, value: reduceMotion ? false : isResume)
        .accessibilityLabel(isResume ? "Resume recording" : "Pause recording")
    }
}

/// Reads the level in its own body so the clock and buttons do not re-render at 15 Hz.
struct LiveWaveform: View {
    let level: () -> Float
    let isLive: Bool

    var body: some View {
        Waveform(level: level(), isLive: isLive)
    }
}

private struct RecordingPreviewHost: View {
    @Namespace private var namespace
    @State private var hint = LanguageHint.pl
    var state: RecordingStore.State = .recording

    var body: some View {
        RecordingView(
            model: { _ in RecordingScreenModel(state: state, elapsed: 605, languageHint: hint, error: nil, recoveredCount: 0) },
            level: { 0.5 }, languageHint: $hint, namespace: namespace, matchesGeometry: true,
            onPause: {}, onResume: {}, onStop: {})
    }
}

#Preview("Light") { RecordingPreviewHost() }
#Preview("Dark") { RecordingPreviewHost().preferredColorScheme(.dark) }
#Preview("AX5") { RecordingPreviewHost().dynamicTypeSize(.accessibility5) }
#Preview("Interrupted") { RecordingPreviewHost(state: .interrupted) }
