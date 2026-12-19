import Foundation
import Testing
@testable import Recap

@MainActor
struct RecorderSupportTests {
    @Test func diskSpaceThresholds() {
        #expect(DiskSpace.canStart(freeBytes: 200_000_000))
        #expect(!DiskSpace.canStart(freeBytes: 199_999_999))
        #expect(DiskSpace.mustStop(freeBytes: 49_999_999))
        #expect(!DiskSpace.mustStop(freeBytes: 50_000_000))
    }

    @Test func levelMeterSilenceIsZeroAndSineIsRMS() {
        var meter = AudioLevelMeter()
        let silence = FakeAudioCapture.makeBuffer(frames: 3_200, silence: true)
        let quiet = meter.process(UnsafeBufferPointer(start: silence.floatChannelData![0], count: 3_200))
        #expect(quiet == [0])

        // A whole number of cycles (3 200 frames hold 29.33 at 440 Hz, so use 480 Hz: 32 cycles).
        let loud = (0..<3_200).map { sinf(Float($0) * 2 * .pi * 480 / 48_000) }
        let values = loud.withUnsafeBufferPointer { meter.process($0) }
        #expect(values.count == 1)
        #expect(abs(values[0] - 0.707) < 0.01)
    }

    @Test func levelMeterCarriesRemainderAcrossBuffers() {
        var meter = AudioLevelMeter()
        let buffer = FakeAudioCapture.makeBuffer(frames: 4_800)
        var total = 0
        for _ in 0..<10 { total += meter.process(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: 4_800)).count }
        #expect(total == 15)
    }

    @Test func sharedStateDefaultsOnEmptySuite() {
        let defaults = UserDefaults(suiteName: "recap.shared.tests.\(UUID().uuidString)")!
        let state = SharedState(defaults: defaults)
        #expect(state.active == false)
        #expect(state.startedAt == nil)
        state.active = true
        state.startedAt = Date(timeIntervalSince1970: 5)
        #expect(state.active)
        #expect(state.startedAt == Date(timeIntervalSince1970: 5))
    }

    @Test func sessionFileDecodesMinimalJSON() throws {
        let session = try JSONDecoder().decode(SessionFile.self, from: Data(#"{"id":"x"}"#.utf8))
        #expect(session.id == "x")
        #expect(session.schema == 1)
        #expect(session.languageHint == .pl)
        #expect(session.gaps.isEmpty)
    }

    @Test func sessionFileWithoutIDDecodesWithEmptyID() throws {
        // Recovery fills the id from the folder name; everything else keeps its default.
        let session = try JSONDecoder().decode(SessionFile.self, from: Data("{}".utf8))
        #expect(session.id.isEmpty)
        #expect(session.languageHint == .pl)
        #expect(session.gaps.isEmpty)
    }

    @Test func contentStateDecodesEmptyJSON() throws {
        let state = try JSONDecoder().decode(RecordingActivityAttributes.ContentState.self, from: Data("{}".utf8))
        #expect(state.isPaused == false)
        #expect(state.pausedElapsed == 0)
    }
}
