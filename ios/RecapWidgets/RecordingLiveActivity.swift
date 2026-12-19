import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The recording's timer on the Lock Screen and in the Dynamic Island. Stop works without opening the app.
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            let view = RecordingActivityPresentation(context.state)
            HStack(spacing: 12) {
                Circle().fill(view.timerRunning ? .red : .orange).frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(view.title)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    RecordingTimerText(state: context.state)
                        .font(.title2)
                }
                Spacer()
                if view.showsResume {
                    Button(intent: ResumeRecordingIntent()) {
                        Label("Resume", systemImage: "play.fill")
                    }
                    .tint(.green)
                }
                Button(intent: StopRecordingIntent()) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .tint(.red)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    let view = RecordingActivityPresentation(context.state)
                    Label(view.title, systemImage: view.compactSymbol)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(view.timerRunning ? .red : .orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RecordingTimerText(state: context.state)
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if RecordingActivityPresentation(context.state).showsResume {
                            Button(intent: ResumeRecordingIntent()) {
                                Label("Resume", systemImage: "play.fill")
                            }
                            .tint(.green)
                        }
                        Button(intent: StopRecordingIntent()) {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .tint(.red)
                    }
                }
            } compactLeading: {
                let view = RecordingActivityPresentation(context.state)
                Image(systemName: view.compactSymbol).foregroundStyle(view.timerRunning ? .red : .orange)
            } compactTrailing: {
                RecordingTimerText(state: context.state)
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: RecordingActivityPresentation(context.state).compactSymbol)
                    .foregroundStyle(RecordingActivityPresentation(context.state).timerRunning ? .red : .orange)
            }
        }
    }
}

private struct RecordingTimerText: View {
    let state: RecordingActivityAttributes.ContentState

    var body: some View {
        Text(
            timerInterval: state.timerReference...Date.distantFuture,
            pauseTime: (state.isPaused || state.interrupted) ? state.timerReference + state.pausedElapsed : nil,
            countsDown: false,
            showsHours: false
        )
        .monospacedDigit()
    }
}
