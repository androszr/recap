import Foundation
import Testing
@testable import Recap

struct RecordingSourceTests {
    @Test func exactlySixRawValues() {
        let raws = Set(RecordingSource.allCases.map(\.rawValue))
        #expect(raws == ["app_button", "control", "shortcut", "widget", "deep_link", "live_activity"])
    }

    @Test func widgetButtonCarriesTheWidgetSource() {
        #expect(StartButtons.widget.source == .widget)
    }

    @Test func cardButtonCarriesTheLiveActivitySource() {
        #expect(StartButtons.liveActivity.source == .liveActivity)
    }

    @Test func startedEventCarriesSourceLanguageAndLocked() {
        let p = RecordingEvents.started(source: .control, languageHint: .pl, locked: true)
        #expect(p.count == 4)
        #expect(p["source"] as? String == "control")
        #expect(p["language_hint"] as? String == "pl")
        #expect(p["locked"] as? Bool == true)
        #expect(p["folder_chosen"] as? Bool == false)
    }

    @Test func failedEventCarriesReasonAndSource() {
        let p = RecordingEvents.failed(reason: "session_activation", source: .liveActivity)
        #expect(p.count == 2)
        #expect(p["reason"] as? String == "session_activation")
        #expect(p["source"] as? String == "live_activity")
    }
}
