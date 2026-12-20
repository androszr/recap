import Foundation

/// Outside buttons start through an intent only the system can run; a link never starts the microphone.
/// The one place that says which source each outside button carries.
enum StartButtons {
    /// The Record widget's button.
    static var widget: OpenAndRecordIntent { OpenAndRecordIntent(source: .widget) }
    /// The "Tap to start recording" card's button.
    static var liveActivity: OpenAndRecordIntent { OpenAndRecordIntent(source: .liveActivity) }
}
