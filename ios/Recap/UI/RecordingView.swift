import SwiftUI

/// The recording screen: a low-glare dark green stage, scrolling and refreshed twice a second, around
/// `RecordingContent`. The stage is dark in light and dark mode alike, so the screen is calm in a meeting room.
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
        // The dock is pinned under the scrolling part and outside the twice-a-second timeline: it changes
        // only with the store's state, which this body reads through `model`.
        let docked = RecordingContent(
            current: model(.now), level: level, languageHint: $languageHint,
            namespace: namespace, matchesGeometry: matchesGeometry,
            onPause: onPause, onResume: onResume, onStop: onStop)
        ScrollView {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                RecordingContent(
                    current: model(context.date), level: level, languageHint: $languageHint,
                    namespace: namespace, matchesGeometry: matchesGeometry,
                    onPause: onPause, onResume: onResume, onStop: onStop, part: .stage)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RecordingContent.Dock(content: docked)
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.l)
        }
        .background(RecapColor.stage.ignoresSafeArea())
        // Dark for this screen only, never the window: the home screen under it keeps the person's choice.
        .environment(\.colorScheme, .dark)
        .onAppear { Analytics.track("screen_viewed", ["screen": "recording"]) }
    }
}

/// Everything the recording screen shows, with no scroll view or timeline so a screen check can render it:
/// the status and timer, the live waveform, the consent line, and the dock (Pause or Resume, Stop).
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
    /// Which part to draw: everything (screen checks), the scrolling stage alone, or the dock alone.
    var part: Part = .all

    enum Part { case all, stage }

    /// Draws only the dock of the given content.
    struct Dock: View {
        let content: RecordingContent
        var body: some View { content.dock }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Space.xl) {
            if let banner = current.banner {
                // Neither notice this screen shows has a button: Resume is in the dock.
                BannerCard(banner: banner)
                    .transition(.opacity)
                    .accessibilitySortPriority(4)
            }
            // Read in this order: timer, status, then the reassurance line.
            VStack(spacing: Space.s) {
                statusLine
                    .accessibilitySortPriority(2)
                DurationText(seconds: Int(max(current.elapsed, 0)))
                    .foregroundStyle(RecapColor.textPrimary)
                    .accessibilityLabel(current.timerAccessibilityLabel)
                    .accessibilitySortPriority(3)
                if let reassurance = current.reassurance {
                    Text(reassurance)
                        .font(.recapBody)
                        .foregroundStyle(RecapColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .accessibilitySortPriority(1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilitySortPriority(5)
            LiveWaveform(level: level, isLive: current.phase == .recording)
                .id(current.recordingNumber)
                .accessibilitySortPriority(3.5)
            Text(RecordingScreenModel.consentLine)
                .font(.recapBody)
                .foregroundStyle(RecapColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilitySortPriority(0)
            if part == .all { dock }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xl)
        .frame(maxWidth: .infinity)
    }

    private var statusTitle: String {
        switch current.phase {
        case .paused, .interrupted: "Paused"
        case .finishing: "Saving"
        default: "Recording"
        }
    }

    /// A small capsule: a red dot while recording, nothing red once paused.
    private var statusLine: some View {
        HStack(spacing: Space.s) {
            Circle()
                .fill(current.phase == .recording ? RecapColor.recording : RecapColor.textSecondary)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(statusTitle)
                .font(.recapChip)
                .foregroundStyle(RecapColor.textSecondary)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.xs)
        .background(RecapColor.textPrimary.opacity(0.08), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    /// The same dock as the entry, changed shape: Pause or Resume, then Stop.
    fileprivate var dock: some View {
        RecordDock(namespace: namespace, morphs: matchesGeometry) {
            primary(current)
                .accessibilitySortPriority(2)
            stopButton
                .disabled(current.phase == .finishing)
                .accessibilitySortPriority(1)
        }
    }

    /// The matched element: the same id as the hero button on the entry, so the system animates between them.
    private var stopButton: some View {
        RecordButton(mode: .recording, glass: false, action: onStop)
            .recordMatched(in: namespace, enabled: matchesGeometry)
    }

    /// Pause is quiet; Resume is the one tinted action (dark green) on the screen.
    @ViewBuilder
    private func primary(_ current: RecordingScreenModel) -> some View {
        let isResume = current.primaryControl == .resume
        Button(action: isResume ? onResume : onPause) {
            Label(isResume ? "Resume" : "Pause", systemImage: isResume ? "play.fill" : "pause.fill")
                .font(.recapHeadline)
                .contentTransition(.symbolEffect(.replace))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isResume ? Color.white : RecapColor.textPrimary)
                .padding(.horizontal, Space.l)
                .frame(maxWidth: .infinity, minHeight: Metric.minTapTarget + Space.s)
                .background(isResume ? RecapColor.accent : RecapColor.textPrimary.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(current.phase == .finishing)
        .symbolEffect(.bounce, value: MotionPolicy(reduceMotion: reduceMotion).allowsSymbolBounce ? isResume : false)
        .recapAnimation(.stateChange, value: isResume)
        .accessibilityIdentifier(AccessibilityID.pauseButton)
        .accessibilityLabel(isResume ? "Resume recording" : "Pause recording")
    }
}

/// Reads the level in its own body so the clock and buttons do not re-render at 15 Hz.
/// The bars belong to one recording: `RecordFlowView` tears the screen down between recordings, and the
/// `.id(recordingNumber)` at the call site keeps a new recording empty even if it ever stays mounted.
/// Pause and resume keep the same id and so keep the bars.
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
