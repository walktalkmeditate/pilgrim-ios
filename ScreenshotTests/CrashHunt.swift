import XCTest

final class CrashHunt: ScreenshotTestCase {
    func testSummaryStaysOpen() {
        app.descendants(matching: .any)["tab_journal"].firstMatch.tap()
        let dot = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'walk_dot_'")).element(boundBy: 0)
        XCTAssertTrue(dot.waitForExistence(timeout: 30))
        dot.tap()
        let details = app.buttons["walk_details_button"].firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 10))
        details.tap()
        for second in 1...20 {
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(app.state, .runningForeground, "gone after \(second) s")
        }
    }
}
