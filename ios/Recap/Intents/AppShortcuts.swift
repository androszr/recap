import AppIntents

/// The phrases Siri understands, and the same actions in Shortcuts and the Action button's settings.
/// English only for now; Polish phrases need a localized catalogue.
struct RecapShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartRecordingIntent(),
            phrases: [
                "Start a meeting in \(.applicationName)",
                "Record in \(.applicationName)",
            ],
            shortTitle: "Start meeting",
            systemImageName: "record.circle"
        )
        AppShortcut(
            intent: TogglePauseIntent(),
            phrases: ["Pause recording in \(.applicationName)"],
            shortTitle: "Pause or resume",
            systemImageName: "pause.circle"
        )
        AppShortcut(
            intent: StopRecordingIntent(),
            phrases: ["Stop recording in \(.applicationName)"],
            shortTitle: "Stop recording",
            systemImageName: "stop.circle"
        )
    }
}
