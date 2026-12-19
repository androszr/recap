#if DEBUG
import ActivityKit
import AVFoundation
import Foundation
import Observation

/// Records one minute at a chosen bit rate and plays it back, behind the recorder's own Live Activity.
@Observable
final class AudioCheck: NSObject, AVAudioPlayerDelegate {
    static let duration: TimeInterval = 60

    private(set) var recordingBitRate: Int?
    private(set) var elapsed: Int = 0
    private(set) var message = ""
    @ObservationIgnored var store: RecordingStore?
    private(set) var recordedRates: [Int] = []

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let liveActivity: any LiveActivityControlling = ActivityKitController()

    nonisolated static func settings(bitRate: Int) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: bitRate,
        ]
    }

    static func fileURL(bitRate: Int) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "audio-check-\(bitRate).m4a")
    }

    var isRecording: Bool { recordingBitRate != nil }

    func record(bitRate: Int, store: RecordingStore) async {
        guard !isRecording else { return }
        guard store.canRecord else { message = "A meeting is being recorded; try again after it."; return }
        let session = AVAudioSession.sharedInstance()
        do {
            guard await AVAudioApplication.requestRecordPermission() else { message = "Microphone is off for this app."; return }
            try liveActivity.start(meetingID: "audio-check-\(bitRate)", state: RecordingActivityAttributes.ContentState())
        } catch {
            message = "No Live Activity, so no recording: \(error.localizedDescription)"
            return
        }
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothHFP])
            try session.setActive(true)
            let url = Self.fileURL(bitRate: bitRate)
            try? FileManager.default.removeItem(at: url)
            let recorder = try AVAudioRecorder(url: url, settings: Self.settings(bitRate: bitRate))
            guard recorder.record(forDuration: Self.duration) else { throw SpikeError.accessDenied }
            self.recorder = recorder
            self.store = store
            recordingBitRate = bitRate
            elapsed = 0
            message = ""
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } catch {
            message = "Could not record: \(error.localizedDescription)"
            await liveActivity.end()
        }
    }

    private func tick() {
        guard let recorder else { return }
        elapsed = Int(recorder.currentTime)
        if !recorder.isRecording || !hasOurActivity || store?.canRecord == false { Task { await stop() } }
    }

    /// The card is the only visible sign of recording; if it is gone, so is the recording.
    private var hasOurActivity: Bool {
        !Activity<RecordingActivityAttributes>.activities.filter { $0.attributes.meetingID.hasPrefix("audio-check-") && $0.activityState == .active }.isEmpty
    }

    func stop() async {
        timer?.invalidate()
        timer = nil
        if let rate = recordingBitRate {
            recorder?.stop()
            if !recordedRates.contains(rate) { recordedRates.append(rate) }
        }
        recorder = nil
        recordingBitRate = nil
        // A real recording that started meanwhile owns the shared session now; leave it running.
        if store?.canRecord != false {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        await liveActivity.end()
    }

    func sceneLeftForeground() { if isRecording { Task { await stop() } } }

    func play(bitRate: Int) {
        guard !isRecording else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: Self.fileURL(bitRate: bitRate))
            player.delegate = self
            player.play()
            self.player = player
            message = "Playing \(bitRate / 1000) kbps"
        } catch {
            message = "Nothing recorded at \(bitRate / 1000) kbps yet."
        }
    }
}
#endif
