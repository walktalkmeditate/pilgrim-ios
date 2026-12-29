import XCTest

/// The Journal with Ink on, from its newest walk to its oldest, and into one of them.
final class InkPathTests: ScreenshotTestCase {
    /// Each test chooses its own paper.
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// With `ink` the switch is held on for this launch only, so that the other tests find the Journal as it is.
    private func launch(_ paper: String, textSize: String = "L", ink: Bool = true) {
        app.launchArguments = [
            "--demo-mode", "-appearanceMode", paper,
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)", "-AppleLocale", "en_US", "-AppleLanguages", "(en-US)"
        ]
        if ink { app.launchArguments += ["-inkEnabled", "<true/>"] }
        app.launch()
        handlePermissionAlerts()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        tapTab("Journal")
        // A touch on the menu is sometimes lost, and the walks with it.
        let seeded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_' AND label CONTAINS '2.8 mi'")).firstMatch
        for _ in 0..<3 where !(ink && seeded.exists) {
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["Seed 32 walks"].firstMatch.tap()
            guard ink else { return }
            if seeded.waitForExistence(timeout: 8) { break }
        }
        XCTAssertTrue(seeded.exists, "the made-up walks are there")
        XCTAssertTrue(app.scrollViews["ink_journal"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 8)
    }

    private func flipTheSwitch(to value: String) {
        tapTab("Settings")
        let toggle = app.switches["ink_toggle"].firstMatch
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp(velocity: .slow) }
        if toggle.value as? String != value {
            // The row is one switch, and only its right end answers.
            let knob = toggle.switches.firstMatch
            if knob.exists { knob.tap() } else { toggle.tap() }
        }
        XCTAssertEqual(toggle.value as? String, value)
    }

    private func openAWalk() {
        let screen = app.frame
        for _ in 0..<6 {
            let walk = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_'")).allElementsBoundByIndex.first {
                $0.frame.minY > 90 && $0.frame.maxY < screen.height * 0.85 && $0.frame.midX < screen.width * 0.6
            }
            if let walk { walk.tap(); break }
            app.scrollViews["ink_journal"].swipeUp(velocity: .slow)
        }
        XCTAssertTrue(app.buttons["ink_whole_walk"].waitForExistence(timeout: 10), "a touch on the water opens the walk")
        Thread.sleep(forTimeInterval: 2)
    }

    func testTheSwitchWorksAtOnceAndBothWays() {
        launch("light", ink: false)
        let dots = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'walk_dot_'"))
        XCTAssertTrue(dots.firstMatch.waitForExistence(timeout: 20), "the Journal is as it was until someone asks for Ink")
        flipTheSwitch(to: "1")
        capture("ink_0_switch")
        tapTab("Journal")
        XCTAssertTrue(app.scrollViews["ink_journal"].waitForExistence(timeout: 20))
        flipTheSwitch(to: "0")
        tapTab("Journal")
        XCTAssertTrue(dots.firstMatch.waitForExistence(timeout: 20))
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
        openAWalk()
        capture("ink_a_opened")
        let whole = app.buttons["ink_whole_walk"]
        app.scrollViews.containing(.button, identifier: "ink_whole_walk").firstMatch.swipeUp()
        XCTAssertLessThan(whole.frame.maxY, app.tabBars.firstMatch.frame.minY, "nothing ends behind the bar")
        whole.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 10), "and the rest is one touch away")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["ink_close_walk"].tap()
        XCTAssertTrue(app.buttons["goshuin_fab"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ink_whole_walk"].exists)
    }

    func testAtNight() {
        launch("dark")
        capture("ink_4_dark")
        app.scrollViews["ink_journal"].swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 2)
        capture("ink_5_dark_below")
        openAWalk()
        capture("ink_b_opened_dark")
    }

    func testUnderTheStarsInTheLargestText() {
        launch("constellation", textSize: "AccessibilityXXXL")
        capture("ink_6_stars")
        for _ in 0..<4 { app.scrollViews["ink_journal"].swipeUp(velocity: .slow) }
        Thread.sleep(forTimeInterval: 2)
        capture("ink_7_stars_moon")
        openAWalk()
        capture("ink_c_opened_stars")
        app.scrollViews.firstMatch.swipeUp()
        capture("ink_d_opened_stars_below")
    }

    func testTheSealHangsFromABranchAndOpensTheBook() {
        launch("light")
        let journal = app.scrollViews["ink_journal"], seal = app.buttons["goshuin_fab"]
        XCTAssertTrue(seal.waitForExistence(timeout: 5))
        journal.swipeUp(velocity: .fast)
        journal.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 3)
        capture("ink_8_branch")
        for _ in 0..<12 { journal.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 2)
        capture("ink_9_first_walk")
        XCTAssertTrue(seal.isHittable)
        seal.tap()
        XCTAssertTrue(app.staticTexts["Goshuin"].firstMatch.waitForExistence(timeout: 10), "the seal opens its book")
    }
}
