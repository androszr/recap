import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The recording's timer on the Lock Screen and in the Dynamic Island. Stop works without opening the app.
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Circle().fill(.red).frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.isPaused ? "Paused" : "Recording")
                        .font(.headline)
                    RecordingTimerText(state: context.state)
                        .font(.title2)
                }
                Spacer()
                Button(intent: StopRecordingIntent()) {
                    Label("Stop", systemImage: "stop.fill")
                }
                .tint(.red)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.isPaused ? "Paused" : "Recording", systemImage: "record.circle")
                        .foregroundStyle(.red)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RecordingTimerText(state: context.state)
                        .font(.title3)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Button(intent: StopRecordingIntent()) {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .tint(.red)
                }
            } compactLeading: {
                Image(systemName: "record.circle").foregroundStyle(.red)
            } compactTrailing: {
                RecordingTimerText(state: context.state)
                    .frame(maxWidth: 56)
            } minimal: {
                Circle().fill(.red).frame(width: 10, height: 10)
            }
        }
    }
}

private struct RecordingTimerText: View {
    let state: RecordingActivityAttributes.ContentState

    var body: some View {
        Text(
            timerInterval: state.timerReference...Date.distantFuture,
            pauseTime: state.isPaused ? state.timerReference + state.pausedElapsed : nil,
            countsDown: false,
            showsHours: false
        )
        .monospacedDigit()
    }
}
