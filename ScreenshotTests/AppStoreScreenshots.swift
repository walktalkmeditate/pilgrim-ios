import XCTest

final class AppStoreScreenshots: ScreenshotTestCase {

    /// The App Store must not show the debug menu.
    override func setUpWithError() throws {
        extraLaunchArguments = ["--store-screenshots"]
        try super.setUpWithError()
    }

    func test01_WalkStart() {
        Thread.sleep(forTimeInterval: 2)
        capture("01_walk_start")
    }

    func test02_ActiveWalkAndMeditation() {
        switchToDarkMode()
        startWalkAndCapture(prefix: "")
    }

    func test03_WalkSummary() {
        tapTab("Journal")
        Thread.sleep(forTimeInterval: 2)

        openFullestWalk()
        Thread.sleep(forTimeInterval: 1)

        let detailsButton = app.buttons["walk_details_button"].firstMatch
        guard detailsButton.waitForExistence(timeout: 3) else {
            capture("04_walk_summary_fallback")
            return
        }

        detailsButton.tap()
        Thread.sleep(forTimeInterval: 3)
        capture("04_walk_summary")

        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        capture("05_walk_stats")

        app.swipeUp()
        // The moon's painting inks itself in once half of it shows.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        Thread.sleep(forTimeInterval: 6)
        capture("06_walk_activity")
    }

    func test04_JournalAndGoshuin() {
        switchToDarkMode()

        tapTab("Journal")
        Thread.sleep(forTimeInterval: 2)
        capture("07_journal")

        let goshuinFab = app.buttons["goshuin_fab"]
        if goshuinFab.waitForExistence(timeout: 3) {
            goshuinFab.tap()
            Thread.sleep(forTimeInterval: 3)
            capture("08_goshuin")

            app.buttons["Done"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1)
        }
    }

    func test05_Settings() {
        switchToDarkMode()
        tapTab("Settings")
        Thread.sleep(forTimeInterval: 2)
        capture("09_settings")
    }

    /// See docs/app-store/storyboard.
    func test06_StoryboardWalk() {
        capture("story_01_path")
        startWalkAndCapture(prefix: "story_")
    }

    func test07_StoryboardVoice() {
        tapTab("Journal")
        Thread.sleep(forTimeInterval: 2)
        openFullestWalk()
        app.buttons["walk_details_button"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        for step in 0..<9 {
            capture("story_04_summary_\(step)")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)))
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// The nine-mile walk is the one with talk, stillness and a transcription.
    private func openFullestWalk() {
        let dots = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'walk_dot_'"))
        let walk = dots.matching(NSPredicate(format: "label CONTAINS ', 9 mi,'")).firstMatch
        XCTAssertTrue(walk.waitForExistence(timeout: 5), "the journal has the nine-mile walk")
        walk.tap()
    }

    private func switchToDarkMode() {
        tapTab("Settings")
        Thread.sleep(forTimeInterval: 1)
        let darkButton = app.buttons["Dark"]
        if darkButton.waitForExistence(timeout: 3) {
            darkButton.tap()
            Thread.sleep(forTimeInterval: 1)
        }
    }
}
