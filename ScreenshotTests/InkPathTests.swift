import XCTest

/// The Journal with Ink on, from its newest walk to its oldest, and into one of them.
final class InkPathTests: ScreenshotTestCase {
    /// Each test chooses its own paper.
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ paper: String, textSize: String = "L") {
        app.launchArguments = [
            "--demo-mode", "-appearanceMode", paper,
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)", "-AppleLocale", "en_US", "-AppleLanguages", "(en-US)"
        ]
        app.launch()
        handlePermissionAlerts()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        tapTab("Journal")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Seed 32 walks"].firstMatch.tap()
        turnInkOn()
        tapTab("Journal")
        XCTAssertTrue(app.scrollViews["ink_journal"].waitForExistence(timeout: 20), "the switch works at once")
        Thread.sleep(forTimeInterval: 8)
    }

    private func turnInkOn() {
        tapTab("Settings")
        let toggle = app.switches["ink_toggle"].firstMatch
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp(velocity: .slow) }
        if toggle.value as? String != "1" {
            // The row is one switch, and only its right end answers.
            let knob = toggle.switches.firstMatch
            if knob.exists { knob.tap() } else { toggle.tap() }
        }
        XCTAssertEqual(toggle.value as? String, "1")
        capture("ink_0_switch")
    }

    func testFromTheNewestWalkToTheOldestAndIntoOne() {
        launch("light")
        capture("ink_1_top")
        let journal = app.scrollViews["ink_journal"]
        journal.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 2)
        capture("ink_2_below")
        journal.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 2)
        capture("ink_3_further")
        let walk = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_'")).allElementsBoundByIndex.first { $0.isHittable }
        walk?.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 10), "a touch on the water opens the walk")
    }

    func testAtNight() {
        launch("dark")
        capture("ink_4_dark")
        app.scrollViews["ink_journal"].swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 2)
        capture("ink_5_dark_below")
    }

    func testUnderTheStarsInTheLargestText() {
        launch("constellation", textSize: "AccessibilityXXXL")
        capture("ink_6_stars")
    }
}
