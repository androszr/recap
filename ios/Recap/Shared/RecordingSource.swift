import AppIntents
import Foundation

/// Where a recording was started from; sent with `recording_started` and `recording_failed`.
/// Compiled into the app and the widget extension. Raw values are the catalogue's, and the intent's
/// parameter values are saved in the person's Shortcuts, so keep both.
nonisolated enum RecordingSource: String, CaseIterable, Sendable, AppEnum {
    case appButton = "app_button"
    case control = "control"
    case shortcut = "shortcut"
    case widget = "widget"
    case deepLink = "deep_link"
    case liveActivity = "live_activity"

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Start source")

    static let caseDisplayRepresentations: [RecordingSource: DisplayRepresentation] = [
        .appButton: "App button",
        .control: "Control Center",
        .shortcut: "Shortcut",
        .widget: "Widget",
        .deepLink: "Link",
        .liveActivity: "Lock Screen card",
    ]
}
