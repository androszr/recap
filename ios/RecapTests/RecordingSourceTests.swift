import Foundation
import Testing
@testable import Recap

struct RecordingSourceTests {
    @Test func exactlySixRawValues() {
        let raws = Set(RecordingSource.allCases.map(\.rawValue))
        #expect(raws == ["app_button", "control", "shortcut", "widget", "deep_link", "live_activity"])
    }

    private func source(_ string: String) -> RecordingSource {
        AppRouter.source(for: URL(string: string)!)
    }

    @Test func fromQueryMapsKnownValues() {
        #expect(source("minutes://record?from=widget") == .widget)
        #expect(source("minutes://record?from=live_activity") == .liveActivity)
    }

    @Test func missingOrUnknownFromIsADeepLink() {
        #expect(source("minutes://record") == .deepLink)
        #expect(source("minutes://record?from=evil") == .deepLink)
        #expect(source("minutes://record?from=control") == .deepLink)
    }

    @Test func recordLinkRoundTripsThroughTheRouter() {
        let url = RecordLinks.recordURL(scheme: "minutes", from: .widget)
        #expect(AppRouter.route(url, scheme: "minutes") == .record)
        #expect(AppRouter.source(for: url) == .widget)
        let card = RecordLinks.recordURL(scheme: "minutes", from: .liveActivity)
        #expect(AppRouter.route(card, scheme: "minutes") == .record)
        #expect(AppRouter.source(for: card) == .liveActivity)
        let plain = RecordLinks.recordURL(scheme: "minutes", from: nil)
        #expect(AppRouter.route(plain, scheme: "minutes") == .record)
    }

    @Test func otherQueriesOnTheRecordLinkStayIgnored() {
        #expect(AppRouter.route(URL(string: "minutes://record?x=1")!, scheme: "minutes") == .ignored)
        #expect(AppRouter.route(URL(string: "minutes://record?from=widget&x=1")!, scheme: "minutes") == .ignored)
        #expect(AppRouter.route(URL(string: "minutes://record?from=evil")!, scheme: "minutes") == .record)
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
