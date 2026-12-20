import SwiftUI
import Testing
@testable import Recap

@MainActor
struct AccessibilityPolicyTests {
    // MARK: ReflowPolicy

    @Test func reflowStacksFromTheFirstAccessibilitySize() {
        #expect(ReflowPolicy.layout(for: .large) == .inline)
        #expect(ReflowPolicy.layout(for: .xxxLarge) == .inline)
        #expect(ReflowPolicy.layout(for: .accessibility1) == .stacked)
        #expect(ReflowPolicy.layout(for: .accessibility5) == .stacked)
    }

    // MARK: MotionPolicy

    @Test func reduceMotionCrossfadesAndStopsEffects() {
        let reduced = MotionPolicy(reduceMotion: true)
        #expect(reduced.transition == .crossfade)
        #expect(!reduced.allowsSymbolEffects)
        #expect(!reduced.allowsWaveformAnimation)
        let full = MotionPolicy(reduceMotion: false)
        #expect(full.transition == .matchedGeometry)
        #expect(full.allowsSymbolEffects && full.allowsWaveformAnimation)
        #expect(reduced.stateChange() != nil && full.stateChange() != nil)
    }

    // MARK: GlassPolicy

    @Test func glassFollowsTransparencyAndContrast() {
        #expect(GlassPolicy.resolve(reduceTransparency: true, contrast: .standard) == .solid)
        #expect(GlassPolicy.resolve(reduceTransparency: true, contrast: .increased) == .solid)
        #expect(GlassPolicy.resolve(reduceTransparency: false, contrast: .increased) == .glassWithBorder)
        #expect(GlassPolicy.resolve(reduceTransparency: false, contrast: .standard) == .glass)
    }

    // MARK: LevelDescription

    @Test func levelWordsAtTheThresholds() {
        #expect(LevelDescription(level: 0) == .silent)
        #expect(LevelDescription(level: 0.019) == .silent)
        #expect(LevelDescription(level: 0.02) == .quiet)
        #expect(LevelDescription(level: 0.15) == .speaking)
        #expect(LevelDescription(level: 0.6) == .loud)
        #expect(LevelDescription(level: 1) == .loud)
        #expect(LevelDescription(level: -3) == .silent)
        #expect(LevelDescription(level: 7) == .loud)
        #expect(LevelDescription(level: .nan) == .silent)
        #expect(LevelDescription.speaking.spoken == "speaking")
    }

    // MARK: MeetingRowAccessibility

    private func row(chip: MeetingRow.Chip = .recorded, handoff: HandoffStatus = .savedOnPhone, startText: String = "09:05") -> MeetingRow {
        var row = MeetingRow(
            id: UUID(), title: "Weekly sync", startText: startText, dateText: "Saturday", duration: 2820,
            languageHint: .pl, chip: chip, audioURL: URL(filePath: "/tmp/a.m4a"), gaps: [])
        row.handoff = handoff
        return row
    }

    @Test func rowLabelNamesTimeLengthLanguageAndStatus() {
        for status in [HandoffStatus.savedOnPhone, .handedToOneDrive, .uploaded, .failed(.transient)] {
            let label = MeetingRowAccessibility.label(for: row(handoff: status))
            #expect(label.hasPrefix("Meeting, 09:05, 47 minutes, Polish"))
            #expect(label.hasSuffix(status.title.lowercased()))
        }
    }

    @Test func rowLabelKeepsTwoDigitMinutes() {
        let label = MeetingRowAccessibility.label(startText: ClockTimeFormat.string(
            Date(timeIntervalSince1970: 9 * 3600 + 5 * 60), locale: Locale(identifier: "en_GB"), timeZone: .gmt),
            duration: 60, language: "Polish", status: "saved", recovered: false)
        #expect(label.contains("09:05"))
        #expect(!label.contains("9:5,"))
    }

    @Test func recoveredMeetingSaysSo() {
        #expect(MeetingRowAccessibility.label(for: row(chip: .recovered)).contains("recovered"))
        #expect(!MeetingRowAccessibility.label(for: row()).contains("recovered"))
    }

    @Test func rowOffersDeleteAndShare() {
        #expect(MeetingRowAccessibility.actions(for: row()) == [.delete, .share])
    }

    // MARK: AccessibilitySnapshot

    @Test func snapshotBucketsTextSize() {
        func size(_ s: DynamicTypeSize) -> String {
            AccessibilitySnapshot(dynamicTypeSize: s, voiceOver: false, reduceMotion: false, reduceTransparency: false).textSize
        }
        #expect(size(.xSmall) == "default")
        #expect(size(.large) == "default")
        #expect(size(.xLarge) == "large")
        #expect(size(.xxxLarge) == "large")
        #expect(size(.accessibility1) == "accessibility")
        #expect(size(.accessibility5) == "accessibility")
    }

    @Test func snapshotCarriesTheFourProperties() {
        let snapshot = AccessibilitySnapshot(dynamicTypeSize: .large, voiceOver: true, reduceMotion: true, reduceTransparency: false)
        #expect(Set(snapshot.properties.keys) == ["text_size", "voiceover", "reduce_motion", "reduce_transparency"])
        #expect(snapshot.properties["voiceover"] as? Bool == true)
        #expect(snapshot.properties["reduce_transparency"] as? Bool == false)
    }

    // MARK: DurationText.spokenLabel

    @Test func spokenTimerReadsUnits() {
        #expect(DurationText.spokenLabel(59).contains("59 seconds"))
        let twelve = DurationText.spokenLabel(725)
        #expect(twelve.contains("12 minutes") && twelve.contains("5 seconds"))
        let hour = DurationText.spokenLabel(3605)
        #expect(hour.contains("1 hour") && hour.contains("5 seconds"))
    }

    // MARK: StateAnnouncement

    @Test func announcesEachChangeOnce() {
        #expect(StateAnnouncement.words(from: .starting, to: .recording) == "Recording started")
        #expect(StateAnnouncement.words(from: .recording, to: .paused) == "Recording paused")
        #expect(StateAnnouncement.words(from: .paused, to: .recording) == "Recording resumed")
        #expect(StateAnnouncement.words(from: .recording, to: .interrupted) == "Recording paused by a call")
        #expect(StateAnnouncement.words(from: .finishing, to: .idle) == "Recording stopped and saved")
        #expect(StateAnnouncement.words(from: .idle, to: .starting) == nil)
        #expect(StateAnnouncement.words(from: .recording, to: .recording) == nil)
    }

    // MARK: Fixture seam

    @Test func fixtureArgumentsParse() {
        let launch = UITestLaunch(arguments: ["app", "-recap-ui-fixture", "recording-interrupted", "-recap-color-scheme", "dark"])
        #expect(launch?.screen == .recordingInterrupted)
        #expect(launch?.colorScheme == .dark)
        #expect(UITestLaunch(arguments: ["app", "-recap-ui-fixture", "onboarding-3"])?.screen == .onboarding(3))
        #expect(UITestLaunch(arguments: ["app", "-recap-ui-fixture", "onboarding-9"]) == nil)
        #expect(UITestLaunch(arguments: ["app", "-recap-ui-fixture", "nope"]) == nil)
        #expect(UITestLaunch(arguments: ["app"]) == nil)
    }

    // MARK: Record dock clearance

    @Test func recordButtonDiameterIsClamped() {
        #expect(RecordButton.diameter(scaled: 50) == 72)
        #expect(RecordButton.diameter(scaled: 90) == 90)
        #expect(RecordButton.diameter(scaled: 200) == 104)
    }

    @Test func listClearanceFollowsTheRecordButton() {
        #expect(RecordDockMetrics.listClearance(diameter: 76, stacked: false) == 132)
        #expect(RecordDockMetrics.listClearance(diameter: 104, stacked: true) >= 104 + 2 * 16 + 16)
        for diameter in [72, 90, 104] as [CGFloat] {
            for stacked in [false, true] {
                #expect(RecordDockMetrics.listClearance(diameter: diameter, stacked: stacked) >= RecordDockMetrics.minimumListClearance)
            }
        }
    }
}
