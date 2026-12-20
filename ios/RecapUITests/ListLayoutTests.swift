import XCTest

/// The meeting list on the real `List`: rows are not stretched, and the last row scrolls clear of the record button.
final class ListLayoutTests: XCTestCase {
    /// The dock's glass reaches this far above the record button at the largest size (its vertical padding), so the last
    /// row must end above the glass, not only above the button.
    private static let dockPadding: CGFloat = 16

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testRowsAreNotStretched() {
        let app = Fixture.launch("list", look: .lightDefault)
        let rows = app.descendants(matching: .any).matching(identifier: AccessibilityID.meetingRow)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), "no meeting rows")
        for index in 0..<rows.count {
            let row = rows.element(boundBy: index)
            guard row.exists else { continue }
            XCTAssertLessThanOrEqual(row.frame.height, 180, "row \(index) is stretched: \(row.frame)")
        }
    }

    /// The lowest bottom edge among the list's visible cells (a cell includes its padding, which the row's own frame leaves out).
    @MainActor
    private func lowestCellBottom(_ list: XCUIElement) -> CGFloat {
        let cells = list.cells.allElementsBoundByIndex.filter { $0.exists && $0.frame.height > 0 }
        return cells.map { $0.frame.maxY }.max() ?? 0
    }

    @MainActor
    func testLastRowClearsTheDock() {
        for look in [Look.lightDefault, .darkAX5] {
            let app = Fixture.launch("list", look: look)
            let button = app.buttons[AccessibilityID.recordButton]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "\(look): no record button")
            let list = app.collectionViews.firstMatch
            XCTAssertTrue(list.cells.firstMatch.waitForExistence(timeout: 10), "\(look): no list cells")
            var previous: CGFloat = -1
            for _ in 0..<10 {
                let bottom = lowestCellBottom(list)
                if bottom == previous { break }
                previous = bottom
                list.swipeUp()
                _ = XCTWaiter.wait(for: [XCTestExpectation()], timeout: 1.0)  // let the scroll come to rest
            }
            let bottom = lowestCellBottom(list)
            XCTAssertLessThanOrEqual(
                bottom, button.frame.minY - Self.dockPadding - 8,
                "\(look): the last row's cell ends at \(bottom), under the record button that starts at \(button.frame.minY)")
            app.terminate()
        }
    }
}
