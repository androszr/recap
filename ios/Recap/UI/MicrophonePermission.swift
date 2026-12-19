import AVFAudio

/// What the person has said about the microphone so far.
enum MicPermission: Equatable {
    case undetermined, granted, denied
}

/// The test seam for the microphone question. The welcome pages ask only this, never speech recognition.
protocol MicrophonePermissionProviding {
    var status: MicPermission { get }
    /// Shows the system question once and returns whether it was granted.
    func request() async -> Bool
}

struct SystemMicrophonePermission: MicrophonePermissionProviding {
    var status: MicPermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .undetermined
        }
    }

    func request() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }
}
