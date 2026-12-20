/// What VoiceOver says once when the recording changes state. Pure; never spoken per tick.
enum StateAnnouncement {
    static func words(from old: RecordingStore.State, to new: RecordingStore.State) -> String? {
        switch (old, new) {
        case (_, .recording) where old == .starting || old == .idle: "Recording started"
        case (.recording, .paused): "Recording paused"
        case (.paused, .recording), (.interrupted, .recording): "Recording resumed"
        case (_, .interrupted): "Recording paused by a call"
        case (_, .idle) where old != .starting: "Recording stopped and saved"
        default: nil
        }
    }
}
