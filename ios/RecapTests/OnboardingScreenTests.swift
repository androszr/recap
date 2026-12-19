import SwiftUI
import Testing
@testable import Recap

@MainActor
private struct IdleMic: MicrophonePermissionProviding {
    var status: MicPermission
    func request() async -> Bool { false }
}

/// Every first-run page in light and dark, at the default and the largest text size.
@MainActor
struct OnboardingScreenTests {
    private func model(_ status: MicPermission) -> OnboardingModel {
        OnboardingModel(defaults: UserDefaults(suiteName: "onboarding-screen-\(UUID().uuidString)")!,
                        permission: IdleMic(status: status), track: { _, _ in })
    }

    @Test func everyPageRenders() {
        for page in OnboardingPage.allCases {
            let problems = ScreenCheck.problems(
                name: "Onboarding \(page)", view: OnboardingPageContent(page: page, model: model(.undetermined)))
            #expect(problems.isEmpty, "\(problems)")
        }
    }

    @Test func deniedMicrophonePageRenders() {
        let problems = ScreenCheck.problems(
            name: "Onboarding microphone denied", view: OnboardingPageContent(page: .microphone, model: model(.denied)))
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func variantsCoverDarkAndAccessibility5() {
        let names = ScreenCheck.standard.map(\.name)
        #expect(names.contains("dark-large"))
        #expect(names.contains("dark-accessibility5"))
    }
}
