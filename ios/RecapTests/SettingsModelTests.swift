import Foundation
import Testing
@testable import Recap

@MainActor
struct SettingsModelTests {
    private func suite() -> (UserDefaults, () -> Void) {
        let name = "settings-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        return (defaults, { defaults.removePersistentDomain(forName: name) })
    }

    @Test func languageDefaultsToPolish() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        #expect(SettingsModel(defaults: defaults, info: [:]).languageHint == .pl)
        defaults.set("xx", forKey: "recording.defaultLanguageHint")
        #expect(SettingsModel(defaults: defaults, info: [:]).languageHint == .pl)
    }

    @Test func settingEnglishIsStoredAndReadBack() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        var told: LanguageHint?
        let model = SettingsModel(defaults: defaults, info: [:], onLanguageChange: { told = $0 })
        model.setLanguageHint(.en)
        #expect(defaults.string(forKey: "recording.defaultLanguageHint") == "en")
        #expect(LanguageHint.storedDefault(in: defaults) == .en)
        #expect(told == .en)
    }

    @Test func usageCountsDefaultOn() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        #expect(SettingsModel(defaults: defaults, info: [:]).shareUsageCounts)
    }

    @Test func turningCountsOffDisablesTheWrapperAtOnce() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        let model = SettingsModel(defaults: defaults, info: [:])
        let client = AnalyticsClient(
            environment: AnalyticsEnvironment(
                key: "key", host: URL(string: "https://example.com")!, isTesting: false,
                defaults: defaults, appVersion: "1", isDebugBuild: true),
            sink: NullSink())
        #expect(client.isEnabled)
        model.setShareUsageCounts(false)
        #expect(defaults.bool(forKey: "analytics.optOut"))
        #expect(model.shareUsageCounts == false)
        #expect(client.isEnabled == false)
        model.setShareUsageCounts(true)
        #expect(client.isEnabled)
    }

    @Test func versionText() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        let full = SettingsModel(defaults: defaults, info: ["CFBundleShortVersionString": "1.2", "CFBundleVersion": "34"])
        #expect(full.versionText == "Version 1.2 (34)")
        #expect(SettingsModel(defaults: defaults, info: [:]).versionText == "Version — (—)")
    }

    @Test func showFirstRunAgainBringsTheWelcomeBack() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        defaults.set(true, forKey: "onboarding.completed")
        #expect(OnboardingModel.shouldShow(defaults) == false)
        SettingsModel(defaults: defaults, info: [:]).showFirstRunAgain()
        #expect(defaults.bool(forKey: "onboarding.completed") == false)
        #expect(OnboardingModel.shouldShow(defaults))
    }

    @Test func replayFlipsTheFlagOnlyWhenCommitted() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        defaults.set(true, forKey: "onboarding.completed")
        let model = SettingsModel(defaults: defaults, info: [:])
        model.commitPendingReplay()
        #expect(OnboardingModel.shouldShow(defaults) == false, "nothing pending, nothing flips")
        model.requestReplay()
        #expect(model.replayPending)
        #expect(OnboardingModel.shouldShow(defaults) == false, "still waiting for the sheet to go")
        model.commitPendingReplay()
        #expect(OnboardingModel.shouldShow(defaults))
        #expect(model.replayPending == false)
    }

    @Test func diagnosticsShowOnlyInDebugBuilds() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        #expect(SettingsModel(defaults: defaults, info: [:]).showsDiagnostics)
    }
}

private struct NullSink: AnalyticsSink {
    func setUp(key: String, host: URL, superProperties: [String: any Sendable], distinctID: String) {}
    func capture(_ event: String, _ properties: [String: any Sendable]) {}
}
