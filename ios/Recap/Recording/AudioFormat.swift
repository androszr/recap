import AVFoundation

/// The one sound format every chunk and every finished meeting uses: mono AAC, 48 kHz, 64 kbit/s.
/// No voice-processing filter sits in front of it.
nonisolated struct AudioFormat: Sendable, Equatable {
    var formatID: AudioFormatID
    var sampleRate: Int
    var channels: Int
    var bitRate: Int

    static let current = AudioFormat(formatID: kAudioFormatMPEG4AAC, sampleRate: 48_000, channels: 1, bitRate: 64_000)

    /// Settings for `AVAudioFile(forWriting:settings:)`.
    var fileSettings: [String: Any] {
        [
            AVFormatIDKey: formatID,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: bitRate,
        ]
    }

    /// What the tap hands on: Float32, non-interleaved, at the file's rate, whatever the route delivers.
    var processingFormat: AVAudioFormat {
        AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Float64(sampleRate), channels: AVAudioChannelCount(channels), interleaved: false)!
    }

    var audioInfo: AudioInfo {
        AudioInfo(codec: "aac", sampleRate: sampleRate, channels: channels, bitrate: bitRate)
    }
}
