import XCTest

/// From the seals to a painting, to a walk in it, to that walk's own card, and back to the scroll.
final class EmakiPathTests: ScreenshotTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        tapTab("Journal")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Seed 32 walks"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 4)
    }

    func testFromSealsToAWalkAndBack() {
        app.buttons["goshuin_fab"].firstMatch.tap()
        app.buttons["Emaki"].firstMatch.tap()
        let moons = app.buttons.matching(identifier: "emaki_moon")
        XCTAssertTrue(moons.firstMatch.waitForExistence(timeout: 20))
        app.swipeLeft()
        Thread.sleep(forTimeInterval: 5)
        capture("emaki_1_scroll")

        moons.element(boundBy: 1).tap()
        XCTAssertTrue(app.images["emaki_painting"].firstMatch.waitForExistence(timeout: 5))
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
}
