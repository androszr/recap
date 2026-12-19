import SwiftUI
import Testing
@testable import Recap

/// Settings in light and dark, at the default and the largest text size (accessibility5).
@MainActor
struct SettingsScreenTests {
    @Test func settingsFormRenders() {
        let defaults = UserDefaults(suiteName: "settings-screen-\(UUID().uuidString)")!
        let model = SettingsModel(defaults: defaults, info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "1"])
        let problems = ScreenCheck.problems(name: "Settings", view: VStack(alignment: .leading) { SettingsRows(model: model, onDiagnostics: {}) })
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func controlsCarryLabels() {
        // The labels live in SettingsForm; the model gives the version text a spoken form too.
        let model = SettingsModel(defaults: UserDefaults(suiteName: "settings-labels-\(UUID().uuidString)")!, info: [:])
        #expect(model.versionText.hasPrefix("Version"))
        #expect(LanguagePill.accessibilityLabel(.en) == "Meeting language: English")
    }
}
