import XCTest

/// Apple's own accessibility audit, run on every fixture screen in light and dark at the default text size and at
/// accessibility5 (the largest). Clipping, hit regions, contrast, element descriptions and traits are only
/// measurable on a live accessibility tree, so this runs in the UI-test bundle (scheme `RecapAccessibility`).
final class AccessibilityAuditTests: XCTestCase {
    /// Everything the audit knows except `.contrast`: it samples pixels behind text, and behind Liquid Glass those pixels
    /// move with the wallpaper, so the same element passes and fails between runs (some findings name no element at
    /// all). Text contrast is checked where it is deterministic: `ContrastTests` resolves every text token against its
    /// surface in light, dark and increased contrast.
    static let audited: XCUIAccessibilityAuditType = XCUIAccessibilityAuditType.all.subtracting(.contrast)

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func audit(_ screen: String) throws {
        // Two looks per screen keeps the gate under about six minutes: light at the default size, dark at AX5.
        for look in [Look.lightDefault, .darkAX5] {
            let app = Fixture.launch(screen, look: look)
            // Let the screen settle before it is inspected.
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "\(screen) \(look): no window")
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "\(screen) \(look): did not launch")
            try app.performAccessibilityAudit(for: Self.audited) { issue in
                if AuditAllowlist.allows(issue) { return true }
                // Reported here with the screen and look, so the finding names its own element; returning true
                // stops the system from reporting the same issue a second time without them.
                let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "no element"
                XCTFail("[\(screen) \(look)] \(issue.compactDescription): \(issue.detailedDescription) — \(element)")
                return true
            }
            app.terminate()
        }
    }

    @MainActor func testList() throws { try audit("list") }
    @MainActor func testEmpty() throws { try audit("empty") }
    @MainActor func testRecord() throws { try audit("record") }
    @MainActor func testRecording() throws { try audit("recording") }
    @MainActor func testRecordingInterrupted() throws { try audit("recording-interrupted") }
    @MainActor func testDetail() throws { try audit("detail") }
    @MainActor func testSettings() throws { try audit("settings") }
    @MainActor func testOnboarding1() throws { try audit("onboarding-1") }
    @MainActor func testOnboarding2() throws { try audit("onboarding-2") }
    @MainActor func testOnboarding3() throws { try audit("onboarding-3") }
    @MainActor func testOnboarding4() throws { try audit("onboarding-4") }
    @MainActor func testBanner() throws { try audit("banner") }
}
