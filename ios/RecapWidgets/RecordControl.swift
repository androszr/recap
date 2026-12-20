import AppIntents
import SwiftUI
import WidgetKit

/// Reads the shared "recording now" flag the app keeps; stale flags from a killed app read as off.
struct RecordingValueProvider: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        SharedState().isRecording(now: .now)
    }
}

/// The Control Center switch: lit while a meeting records, and one tap stops it.
/// A start follows `LaunchPolicy` (open the app first by default); the kind never changes, so placed controls keep working.
struct RecordControl: ControlWidget {
    static let kind = (Bundle.main.bundleIdentifier ?? "recap") + ".record"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: RecordingValueProvider()) { isOn in
            ControlWidgetToggle("Record meeting", isOn: isOn, action: RecordToggleIntent()) { isOn in
                Label(isOn ? "Recording" : "Record meeting", systemImage: isOn ? "record.circle.fill" : "record.circle")
                    .accessibilityLabel(isOn ? "Stop recording" : "Start recording")
            }
            .tint(.red)
        }
        .displayName("Record meeting")
        .description("Shows whether a meeting is recording; starts or stops it.")
    }
}
