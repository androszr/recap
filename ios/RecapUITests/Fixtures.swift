import XCTest

/// The launch seam shared by the accessibility UI tests: a fixture screen, an appearance and a text size,
/// all passed as launch arguments to the Debug build (see `Debug/UITestLaunch.swift` in the app).
enum Look: CaseIterable {
    case lightDefault, darkDefault, lightAX5, darkAX5

    var scheme: String { self == .lightDefault || self == .lightAX5 ? "light" : "dark" }
    var isAX5: Bool { self == .lightAX5 || self == .darkAX5 }
    var sizeCategory: String { isAX5 ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL" }
}

enum Fixture {
    /// Every screen the audits cover. Diagnostics is developer-only and not here.
    static let screens = [
        "list", "empty", "record", "recording", "recording-interrupted", "detail", "settings",
        "onboarding-1", "onboarding-2", "onboarding-3", "onboarding-4", "banner",
    ]

    @MainActor
    static func launch(_ screen: String, look: Look) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-recap-ui-fixture", screen,
            "-recap-color-scheme", look.scheme,
            "-UIPreferredContentSizeCategoryName", look.sizeCategory,
            "-AppleLanguages", "(en)",
        ]
        app.launch()
        return app
    }
}
