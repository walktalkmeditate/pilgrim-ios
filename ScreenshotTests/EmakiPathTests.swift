import XCTest

/// From the seals to a painting, to a walk in it, to that walk's own card, and back to the scroll.
final class EmakiPathTests: ScreenshotTestCase {
    /// Each test chooses its own text size.
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(textSize: String = "L") {
        app.launchArguments = ["--demo-mode", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        handlePermissionAlerts()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        tapTab("Journal")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Seed 32 walks"].firstMatch.tap()
        // The journal counts them once the last is saved, and until then the scroll waits behind the saving.
        let counted = app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*3[2-9] walks.*"))
        XCTAssertTrue(counted.firstMatch.waitForExistence(timeout: 60), "all the walks are saved")
    }

    func testFromSealsToAWalkAndBack() {
        launch()
        app.buttons["goshuin_fab"].firstMatch.tap()
        app.buttons["Emaki"].firstMatch.tap()
        let moons = app.buttons.matching(identifier: "emaki_moon")
        XCTAssertTrue(moons.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(moonInFront(moons), 0)
        app.swipeLeft(velocity: 4000)
        Thread.sleep(forTimeInterval: 5)
        XCTAssertEqual(moonInFront(moons), 1, "however fast, one flick turns one page")
        capture("emaki_1_scroll")

        moons.element(boundBy: 1).tap()
        XCTAssertTrue(app.images["emaki_painting"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        capture("emaki_2_whole")
        app.buttons["Walks"].firstMatch.tap()
        app.collectionViews.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Open this walk"].waitForExistence(timeout: 5))
        capture("emaki_2_painting")

        app.buttons["Open this walk"].tap()
        let card = app.buttons["emaki_card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the summary has a card")
        for _ in 0..<12 where !card.isHittable { app.swipeUp() }
        // It waits until half of it shows.
        app.swipeUp()
        Thread.sleep(forTimeInterval: 4)
        capture("emaki_3_card")
        card.tap()
        XCTAssertTrue(moons.firstMatch.waitForExistence(timeout: 20))
    }

    /// Counted from the newest.
    private func moonInFront(_ moons: XCUIElementQuery) -> Int? {
        let middle = app.windows.firstMatch.frame.midX, months = DateFormatter()
        months.dateFormat = "MMMM yyyy"
        let front = moons.allElementsBoundByIndex.min { abs($0.frame.midX - middle) < abs($1.frame.midX - middle) }
        guard let month = (front?.value as? String).flatMap(months.date) else { return nil }
        return Calendar.current.dateComponents([.month], from: month, to: months.date(from: months.string(from: Date())) ?? Date()).month
    }

    /// Opened before its paint is dry, with the text as large as it goes.
    func testPaintingOpenedEarly_isPaintedAndFindsWalksInLargeText() {
        launch(textSize: "AccessibilityXXXL")
        continueAfterFailure = true
        app.buttons["goshuin_fab"].firstMatch.tap()
        app.buttons["Emaki"].firstMatch.tap()
        let moon = app.buttons["emaki_moon"].firstMatch
        XCTAssertTrue(moon.waitForExistence(timeout: 20))
        moon.tap()
        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        let isPainted = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: share)
        XCTAssertEqual(XCTWaiter.wait(for: [isPainted], timeout: 20), .completed, "the painting arrives")

        let open = app.buttons["Open this walk"]
        chooseFirstWalk()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(open.frame), "the way to the walk is on the screen")
        XCTAssertGreaterThan(app.images["emaki_painting"].firstMatch.frame.width, app.windows.firstMatch.frame.width / 2, "the words leave room for the painting")
        capture("emaki_4_large_text")
        chooseFirstWalk()
        XCTAssertTrue(open.waitForNonExistence(timeout: 5), "choosing it again lets the mist lift")
    }

    private func chooseFirstWalk() {
        app.buttons["Walks"].firstMatch.tap()
        app.collectionViews.buttons.firstMatch.tap()
    }
}
