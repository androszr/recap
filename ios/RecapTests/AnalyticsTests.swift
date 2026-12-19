import Foundation
import Testing
@testable import Recap

final class RecordingSink: AnalyticsSink {
    var setUpCalls = 0
    var superProperties: [String: any Sendable] = [:]
    var distinctID = ""
    var events: [(name: String, properties: [String: any Sendable])] = []

    func setUp(key: String, host: URL, superProperties: [String: any Sendable], distinctID: String) {
        setUpCalls += 1
        self.superProperties = superProperties
        self.distinctID = distinctID
    }

    func capture(_ event: String, _ properties: [String: any Sendable]) {
        events.append((event, properties))
    }
}

struct AnalyticsTests {
    private let suite = "recap.analytics.tests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suite)!
    }

    private func environment(key: String = "phc_test", isTesting: Bool = false) -> AnalyticsEnvironment {
        AnalyticsEnvironment(
            key: key,
            host: URL(string: "https://eu.i.posthog.com")!,
            isTesting: isTesting,
            defaults: defaults,
            appVersion: "0.1.0",
            isDebugBuild: true
        )
    }

    private func finish() {
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func emptyKeyCapturesNothing() {
        defer { finish() }
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(key: ""), sink: sink)
        client.track("app_opened", ["launch": "cold"])
        #expect(client.isEnabled == false)
        #expect(sink.events.isEmpty)
        #expect(sink.setUpCalls == 0)
    }

    @Test func testingCapturesNothing() {
        defer { finish() }
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(isTesting: true), sink: sink)
        client.track("app_opened", ["launch": "cold"])
        #expect(client.isEnabled == false)
        #expect(sink.events.isEmpty)
    }

    @Test func optOutCapturesNothing() {
        defer { finish() }
        defaults.set(true, forKey: "analytics.optOut")
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(), sink: sink)
        client.track("app_opened", ["launch": "cold"])
        #expect(client.isEnabled == false)
        #expect(sink.events.isEmpty)
    }

    @Test func switchingCountsBackOnSetsUpOnceBeforeTheFirstCapture() {
        defer { finish() }
        defaults.set(true, forKey: "analytics.optOut")
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(), sink: sink)
        #expect(sink.setUpCalls == 0)
        client.track("app_opened", ["launch": "warm"])
        #expect(sink.events.isEmpty)
        defaults.set(false, forKey: "analytics.optOut")
        client.track("app_opened", ["launch": "warm"])
        client.track("app_opened", ["launch": "warm"])
        #expect(sink.setUpCalls == 1)
        #expect(sink.events.count == 2)
    }

    @Test func missingOptOutKeyMeansEnabled() {
        defer { finish() }
        #expect(defaults.object(forKey: "analytics.optOut") == nil)
        let client = AnalyticsClient(environment: environment(), sink: RecordingSink())
        #expect(client.isEnabled)
    }

    @Test func enabledCapturesWithSuperProperties() {
        defer { finish() }
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(), sink: sink)
        client.track("app_opened", ["launch": "warm"])
        #expect(sink.events.count == 1)
        #expect(sink.events.first?.name == "app_opened")
        #expect(sink.events.first?.properties["launch"] as? String == "warm")
        #expect(sink.superProperties["app"] as? String == "recap")
        #expect(sink.superProperties["app_version"] as? String == "0.1.0")
        #expect(sink.superProperties["platform"] as? String == "ios")
        #expect(sink.superProperties["build"] as? String == "debug")
    }

    @Test func longStringsAreDroppedAndShortValuesPass() {
        defer { finish() }
        let sink = RecordingSink()
        let client = AnalyticsClient(environment: environment(), sink: sink)
        let long = String(repeating: "a", count: 65)
        let edge = String(repeating: "b", count: 64)
        client.track("app_opened", ["long": long, "edge": edge, "count": 3, "flag": true])
        let properties = sink.events.first?.properties ?? [:]
        #expect(properties["long"] == nil)
        #expect(properties["edge"] as? String == edge)
        #expect(properties["count"] as? Int == 3)
        #expect(properties["flag"] as? Bool == true)
    }

    @Test func anonymousIDIsStableAcrossClients() {
        defer { finish() }
        let first = RecordingSink()
        let second = RecordingSink()
        _ = AnalyticsClient(environment: environment(), sink: first)
        _ = AnalyticsClient(environment: environment(), sink: second)
        #expect(!first.distinctID.isEmpty)
        #expect(first.distinctID == second.distinctID)
        #expect(defaults.string(forKey: "analytics.anonymousID") == first.distinctID)
    }

    @Test func emptyStoredIDIsReplaced() {
        defer { finish() }
        defaults.set("", forKey: "analytics.anonymousID")
        let sink = RecordingSink()
        _ = AnalyticsClient(environment: environment(), sink: sink)
        #expect(!sink.distinctID.isEmpty)
        #expect(defaults.string(forKey: "analytics.anonymousID") == sink.distinctID)
    }
}
