import XCTest

/// The main actions sit in thumb reach (the bottom third of the window), fully on screen, are at least 44 pt
/// and carry the labels VoiceOver reads.
final class ReachAndTargetTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private struct Primary {
        let screen: String
        let id: String
        let label: String
        /// Whether the button must also sit in the bottom third at the largest size.
        let bottomThirdAtAX5: Bool
    }

    private static let primaries = [
        Primary(screen: "record", id: AccessibilityID.recordButton, label: "Start recording", bottomThirdAtAX5: true),
        Primary(screen: "recording", id: AccessibilityID.pauseButton, label: "Pause recording", bottomThirdAtAX5: true),
        Primary(screen: "recording", id: AccessibilityID.stopButton, label: "Stop recording", bottomThirdAtAX5: true),
        Primary(screen: "onboarding-1", id: AccessibilityID.continueButton, label: "Continue", bottomThirdAtAX5: true),
        // The player's four stacked controls are taller than a third of the screen at the largest size: there it must
        // be fully on screen and tappable, and at the default size it is in the bottom third.
        Primary(screen: "detail", id: AccessibilityID.playButton, label: "Play", bottomThirdAtAX5: false),
    ]

    @MainActor
    func testPrimaryActionsAreInReach() throws {
        for primary in Self.primaries {
            for look in [Look.lightDefault, .darkAX5] {
                let app = Fixture.launch(primary.screen, look: look)
                let button = app.buttons[primary.id].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 10), "\(primary.screen) \(look): \(primary.id) missing")
                let window = app.windows.firstMatch.frame
                let frame = button.frame
                XCTAssertTrue(button.isHittable, "\(primary.id) \(look): not hittable")
                XCTAssertTrue(window.contains(frame), "\(primary.id) \(look): not fully on screen \(frame) in \(window)")
                XCTAssertGreaterThanOrEqual(frame.width, 44, "\(primary.id) \(look): narrower than 44 pt")
                XCTAssertGreaterThanOrEqual(frame.height, 44, "\(primary.id) \(look): shorter than 44 pt")
                if !look.isAX5 || primary.bottomThirdAtAX5 {
                    XCTAssertGreaterThanOrEqual(
                        frame.minY, window.height * 2 / 3, "\(primary.id) \(look): above the bottom third")
                }
                XCTAssertEqual(button.label, primary.label, "\(primary.id) \(look): wrong label")
                app.terminate()
            }
        }
    }

    @MainActor
    func testEveryButtonIsAtLeast44Points() throws {
        for screen in ["list", "recording", "detail", "onboarding-2"] {
            let app = Fixture.launch(screen, look: .lightDefault)
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 10), "\(screen): no buttons")
            // System bars size their own buttons (36 pt tall, with a hit region larger than the glass); the audit's
            // hit-region check covers them. Everything the app draws is held to 44 pt here.
            let barButtons = Set(app.navigationBars.buttons.allElementsBoundByIndex.map(\.identifier))
                .union(app.navigationBars.buttons.allElementsBoundByIndex.map(\.label))
            for button in app.buttons.allElementsBoundByIndex where button.exists && button.isHittable {
                let frame = button.frame
                guard !frame.isEmpty, !barButtons.contains(button.label) else { continue }
                XCTAssertGreaterThanOrEqual(frame.height, 44, "\(screen): \(button.label) is \(frame.height) pt tall")
                XCTAssertGreaterThanOrEqual(frame.width, 44, "\(screen): \(button.label) is \(frame.width) pt wide")
            }
            app.terminate()
        }
    }
}
