import AppIntents
import SwiftUI
import WidgetKit

/// The Control Center button (and Action button choice) that starts a meeting.
/// A locked start follows `LaunchPolicy`: `ControlIntent` opens the app first (the default) or records here.
struct RecordControl: ControlWidget {
    static let kind = (Bundle.main.bundleIdentifier ?? "recap") + ".record"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LaunchPolicy.ControlIntent(source: .control)) {
                Label("Record meeting", systemImage: "record.circle")
                    .accessibilityLabel("Start recording")
            }
        }
        .displayName("Record meeting")
        .description("Starts recording a meeting.")
    }
}
