import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The recording's timer on the Lock Screen and in the Dynamic Island, with Pause and Stop.
/// Red means recording and nothing else.
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            LockScreenCard(state: context.state, isStale: context.isStale)
                // The recording screen's dark green stage, so the card reads as the same place.
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(ActivityColor.stage)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let view = RecordingActivityPresentation(state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(view.title, systemImage: view.compactSymbol)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(view.timerRunning ? .red : .secondary)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if LiveActivityTimerModel(state) != .needsTap {
                        RecordingTimerText(state: state)
                            .font(.title2)
                            .minimumScaleFactor(0.7)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ControlButtons(state: state, showsStart: true)
                }
            } compactLeading: {
                Image(systemName: view.compactSymbol)
                    .foregroundStyle(view.timerRunning ? .red : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityLabel(view.title)
            } compactTrailing: {
                if LiveActivityTimerModel(state) != .needsTap {
                    RecordingTimerText(state: state)
                        .frame(maxWidth: 56)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            } minimal: {
                Image(systemName: view.compactSymbol)
                    .foregroundStyle(view.timerRunning ? .red : .secondary)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityLabel(view.title)
            }
        }
    }
}

/// The app's colours, repeated here: the widget target does not compile the app's design system.
private enum ActivityColor {
    /// The recording stage, #0C1A13, a little see-through so the Lock Screen glass shows.
    static let stage = Color(red: 12 / 255, green: 26 / 255, blue: 19 / 255).opacity(0.85)
    /// The app's Dark Mode green for Resume (#267D4D), keeping white text above 4.5:1.
    static let resume = Color(red: 38 / 255, green: 125 / 255, blue: 77 / 255)
}

private struct LockScreenCard: View {
    let state: RecordingActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let view = RecordingActivityPresentation(state, isStale: isStale)
        let card = VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) { header(view, spacer: true) }
                VStack(alignment: .leading, spacing: 4) { header(view, spacer: false) }
            }
            ControlButtons(state: state)
        }
        .padding()
        .opacity(state.needsTap && isStale ? 0.5 : 1)
        if state.needsTap {
            Button(intent: StartButtons.liveActivity) { card }
                .buttonStyle(.plain)
        } else {
            card
        }
    }
}

private extension LockScreenCard {
    @ViewBuilder func header(_ view: RecordingActivityPresentation, spacer: Bool) -> some View {
        Label(view.title, systemImage: view.compactSymbol)
            .font(.headline)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .foregroundStyle(view.timerRunning ? .red : .primary)
        if spacer { Spacer() }
        if LiveActivityTimerModel(state) != .needsTap {
            RecordingTimerText(state: state)
                .font(.title)
                .minimumScaleFactor(0.7)
        }
    }
}

/// Pause or Resume beside Stop. The "Tap to start" card has neither: on the Lock Screen the card itself is
/// the start button, so only the Dynamic Island's expanded region (`showsStart`) draws a Start button.
private struct ControlButtons: View {
    let state: RecordingActivityAttributes.ContentState
    var showsStart = false

    var body: some View {
        if state.needsTap {
            if showsStart {
                Button(intent: StartButtons.liveActivity) {
                    Label("Start recording", systemImage: "record.circle")
                        .frame(maxWidth: .infinity)
                }
                .tint(.red)
                .accessibilityLabel("Start recording")
            }
        } else {
            HStack(spacing: 12) {
                if state.interrupted {
                    Button(intent: ResumeRecordingIntent()) {
                        Label("Resume", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .tint(ActivityColor.resume)
                    .accessibilityLabel("Resume recording")
                } else {
                    Button(intent: TogglePauseIntent()) {
                        Label(state.isPaused ? "Resume" : "Pause", systemImage: state.isPaused ? "play.fill" : "pause.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .frame(maxWidth: .infinity)
                    }
                    .tint(.primary)
                    .accessibilityLabel(state.isPaused ? "Resume recording" : "Pause recording")
                }
                Button(intent: StopRecordingIntent()) {
                    Label("Stop", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .tint(.red)
                .accessibilityLabel("Stop recording")
            }
        }
    }
}

/// Counts while recording; shows the frozen time when paused. Two-digit minutes always.
private struct RecordingTimerText: View {
    let state: RecordingActivityAttributes.ContentState

    var body: some View {
        Group {
            switch LiveActivityTimerModel(state) {
            case .running(let since):
                Text(timerInterval: since...Date.distantFuture, countsDown: false, showsHours: false)
                    .accessibilityLabel("Recording time")
                    .accessibilityValue(Text(timerInterval: since...Date.distantFuture, countsDown: false, showsHours: false))
            case .paused(let elapsed), .waitingAfterCall(let elapsed):
                Text(Self.frozen(elapsed))
                    .accessibilityLabel("Recording time")
                    .accessibilityValue(Text(Self.frozen(elapsed)))
            case .needsTap:
                EmptyView()
            }
        }
        .monospacedDigit()
        .contentTransition(.numericText())
        .accessibilityAddTraits(.updatesFrequently)
    }

    private static func frozen(_ elapsed: TimeInterval) -> String {
        let total = Int(max(0, elapsed))
        let duration = Duration.seconds(total)
        return total >= 3600
            ? duration.formatted(.time(pattern: .hourMinuteSecond))
            : duration.formatted(.time(pattern: .minuteSecond))
    }
}
