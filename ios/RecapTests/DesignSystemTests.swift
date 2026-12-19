import SwiftUI
import Testing
@testable import Recap

@MainActor
struct DesignSystemTests {
    @Test func reduceMotionDropsScrollAndPress() {
        #expect(Motion.animation(for: .scroll, reduceMotion: true) == nil)
        #expect(Motion.animation(for: .press, reduceMotion: true) == nil)
        #expect(Motion.animation(for: .press, reduceMotion: false) != nil)
    }

    @Test func motionPolicy() {
        let reduced = MotionPolicy(reduceMotion: true)
        #expect(!reduced.allowsScale && !reduced.allowsScroll && !reduced.allowsSymbolBounce)
        let full = MotionPolicy(reduceMotion: false)
        #expect(full.allowsScale && full.allowsScroll && full.allowsSymbolBounce)
    }

    @Test func hapticMapping() {
        #expect(HapticEvent.recordStart.feedback == .start)
        #expect(HapticEvent.recordStop.feedback == .stop)
        #expect(HapticEvent.selection.feedback == .selection)
        #expect(HapticEvent.warning.feedback == .warning)
    }

    @Test func recordButtonHapticFollowsTheChange() {
        #expect(RecordButton.hapticEvent(from: .idle, to: .recording) == .recordStart)
        #expect(RecordButton.hapticEvent(from: .recording, to: .idle) == .recordStop)
        #expect(RecordButton.hapticEvent(from: .paused, to: .idle) == .recordStop)
        #expect(RecordButton.hapticEvent(from: .recording, to: .paused) == .pause)
        #expect(RecordButton.hapticEvent(from: .paused, to: .recording) == .resume)
        #expect(RecordButton.hapticEvent(from: .recording, to: .recording) == nil)
    }

    @Test func tokens() {
        #expect(Metric.recordButtonRange.lowerBound >= 72)
        #expect(Metric.minTapTarget >= 44)
    }

    @Test func recordButtonLabels() {
        #expect(RecordButton.accessibilityLabel(for: .idle) == "Start recording")
        #expect(RecordButton.accessibilityLabel(for: .recording) == "Stop recording")
        #expect(RecordButton.accessibilityLabel(for: .paused) == "Stop recording")
    }

    @Test func languagePillLabels() {
        let labels = LanguageHint.allCases.map(LanguagePill.accessibilityLabel)
        #expect(Set(labels).count == 3)
        #expect(labels.contains("Meeting language: Polish"))
        #expect(labels.contains("Meeting language: English"))
        #expect(labels.contains("Meeting language: Polish and English"))
    }

    @Test func statusChipLabelsDistinctAndOnlyRecordingIsRed() {
        let kinds = StatusChip.Kind.allCases
        #expect(kinds.allSatisfy { !$0.accessibilityLabel.isEmpty && !$0.title.isEmpty && !$0.symbol.isEmpty })
        #expect(Set(kinds.map(\.accessibilityLabel)).count == kinds.count)
        for kind in kinds {
            #expect((kind.tint == RecapColor.recording) == (kind == .recording))
        }
    }
}
