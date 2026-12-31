import XCTest

/// The Journal with Ink on, from its newest walk to its oldest, and into one of them.
final class InkPathTests: ScreenshotTestCase {
    /// Each test chooses its own paper.
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// An app that is left walking is started again by the system, without the arguments of the next test.
    override func tearDownWithError() throws { app.terminate() }

    /// With `ink` the switch is held on for this launch only, so that the other tests find the Journal as it is.
    private func launch(_ paper: String, textSize: String = "L", ink: Bool = true, isFresh: Bool = false) {
        app.launchArguments = [
            "--demo-mode", "-appearanceMode", paper,
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)", "-AppleLocale", "en_US", "-AppleLanguages", "(en-US)",
            // Or the stream plays through the speakers of whoever sits at this Mac.
            "-soundsEnabled", "<false/>",
            // As on the first day.
            "-inkStrolled", "<false/>", "-inkStrollHints", "<integer>0</integer>"
        ]
        if ink { app.launchArguments += ["-inkEnabled", "<true/>"] }
        app.launch()
        handlePermissionAlerts()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        tapTab("Journal")
        // A touch on the menu is sometimes lost, and the walks with it.
        let seeded = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_' AND label CONTAINS '2.8 mi'")).firstMatch
        if isFresh, seeded.waitForExistence(timeout: 5) {
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["Clear all walks"].firstMatch.tap()
            XCTAssertTrue(seeded.waitForNonExistence(timeout: 10))
        }
        for _ in 0..<3 where !(ink && seeded.exists) {
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["Seed 32 walks"].firstMatch.tap()
            guard ink else { return }
            if seeded.waitForExistence(timeout: 15) { break }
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

    /// The land at the top comes and goes with the switch, and the page is moved by as much.
    func testTheSwitchStaysUnderTheFinger() {
        launch("dark", ink: false)
        flipTheSwitch(to: "0")
        let toggle = app.switches["ink_toggle"].firstMatch, page = app.scrollViews.firstMatch
        var moved: [String] = []
        for down in [90.0, -150.0] {
            let from = page.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: down)), withVelocity: .slow, thenHoldForDuration: 0.4)
            for value in ["1", "0"] {
                let before = toggle.frame.minY
                toggle.switches.firstMatch.tap()
                Thread.sleep(forTimeInterval: 1.6)
                XCTAssertEqual(toggle.value as? String, value)
                if abs(toggle.frame.minY - before) > 1 { moved.append("to \(value): \(before) -> \(toggle.frame.minY)") }
            }
        }
        XCTAssertEqual(moved, [])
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

    /// Held, the walker takes off their hat, and let go they walk into the past until somebody touches the land.
    func testTheWalkerIsHeldAndWalksIntoThePast() {
        launch("light")
        let walker = app.descendants(matching: .any)["ink_walker"].firstMatch, land = app.scrollViews["ink_journal"]
        XCTAssertTrue(walker.waitForExistence(timeout: 5))
        let sign = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_'")).firstMatch, before = sign.frame.minY
        walker.press(forDuration: 0.3)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(sign.frame.minY, before, accuracy: 1, "let go too soon")
        walker.press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 6)
        XCTAssertLessThan(sign.frame.minY, before - 60)
        capture("stroll_1")
        land.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let there = sign.frame.minY
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(sign.frame.minY, there, accuracy: 3, "a touch stops them")
        XCTAssertTrue(walker.isHittable || walker.exists, "and opens no walk")
        XCTAssertFalse(app.buttons["Close"].exists)
    }

    /// Held, a lake asks for the other walks from its place, and let go the land goes to the next.
    func testTheSameWaterAnswers() {
        launch("light", isFresh: true)
        let lakes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ink_walk_' AND label CONTAINS 'December 28, 2.0 mi'"))
        let lake = lakes.firstMatch, before = lake.frame.minY
        XCTAssertTrue(lake.exists)
        lake.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).press(forDuration: 4)
        Thread.sleep(forTimeInterval: 5)
        capture("same_water")
        XCTAssertFalse(app.buttons["Close"].exists, "it opens no walk")
        XCTAssertTrue(!lake.exists || abs(lake.frame.minY - before) > 40, "the land has moved on")
    }

    /// The lantern makes dusk, a word lights its walks, a light opens its walk, and touched again the lantern makes it day.
    func testTheLandIsAskedAtDusk() {
        launch("light")
        let lantern = app.buttons["ink_lantern"].firstMatch, field = app.textFields["ink_ask"].firstMatch
        XCTAssertTrue(lantern.waitForExistence(timeout: 5))
        capture("ask_0_day")
        lantern.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        capture("ask_1_dusk")
        field.tap()
        field.typeText("gate\n")
        let lamp = app.buttons["ink_lamp"].firstMatch
        XCTAssertTrue(lamp.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 4)
        capture("ask_2_lights")
        let next = app.buttons["ink_next_light"].firstMatch
        if next.exists {
            next.tap()
            Thread.sleep(forTimeInterval: 4)
            capture("ask_3_next")
        }
        lamp.tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(field.isHittable, "a light opens its walk")
        capture("ask_4_walk")
        app.buttons["ink_close_walk"].firstMatch.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5), "and coming back it is still dusk")
        field.tap()
        field.typeText("x\n")
        XCTAssertTrue(app.staticTexts["The land stays dark."].waitForExistence(timeout: 4))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.scrollViews["ink_journal"].coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3), "a touch on the land puts the keyboard away")
        capture("ask_5_dark")
        lantern.tap()
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertFalse(field.exists)
        capture("ask_6_day")
    }

    /// Beside its picture a year has a film, and it can be shared.
    func testAYearIsAFilm() {
        launch("light")
        app.scrollViews["ink_journal"].pinch(withScale: 0.4, velocity: -2)
        let film = app.buttons["ink_year_film"].firstMatch, share = app.buttons["ink_years_share"].firstMatch
        XCTAssertTrue(film.waitForExistence(timeout: 8))
        for _ in 0..<60 where !share.isEnabled { Thread.sleep(forTimeInterval: 0.5) }
        app.switches["Share with words"].firstMatch.switches.firstMatch.tap()
        film.tap()
        let stage = app.buttons["ink_film"].firstMatch
        XCTAssertTrue(stage.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 10)
        capture("film_1")
        stage.tap()
        XCTAssertEqual(stage.label, "Play the film")
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 90))
        capture("film_2_share")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.386, dy: 0.4)).tap()
        Thread.sleep(forTimeInterval: 3)
        capture("film_3_saving")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for word in ["Allow", "Allow Full Access", "Add to Photos", "OK"] where springboard.buttons[word].exists { springboard.buttons[word].tap() }
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.state, .runningForeground, "saving it does not end the app")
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

    private func isSelected(_ tab: String) -> Bool { app.tabBars.buttons[tab].isSelected }

    func testPathAndTheWayToTheJournal() {
        launch("light")
        tapTab("Path")
        Thread.sleep(forTimeInterval: 3)
        capture("path_1_wander")
        app.buttons["honor"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("path_2_honor")
        app.buttons["seek"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("path_3_seek")
        app.buttons["wander"].tap()
        tapTab("Journal")
        Thread.sleep(forTimeInterval: 2)
        capture("path_4_journal")
        // By hand there and back, and the tab goes along.
        let land = app.scrollViews["ink_journal"]
        land.swipeDown()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(isSelected("Path"))
        XCTAssertTrue(app.buttons["start_walk_button"].isHittable)
        land.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(isSelected("Journal"))
        // From far down.
        for _ in 0..<4 { land.swipeUp(velocity: .fast) }
        tapTab("Path")
        Thread.sleep(forTimeInterval: 2)
        capture("path_5_home")
        XCTAssertTrue(app.buttons["start_walk_button"].isHittable)
    }

    func testTheJournalInvitesOnce() {
        app.launchArguments = [
            "--demo-mode", "--ink-invitation", "-inkInvited", "<false/>", "-appearanceMode", "light", "-AppleLocale", "en_US", "-AppleLanguages", "(en-US)"
        ]
        app.launch()
        handlePermissionAlerts()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        tapTab("Journal")
        let show = app.buttons["ink_invitation_show"]
        if !show.waitForExistence(timeout: 12) {
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["Seed 32 walks"].firstMatch.tap()
        }
        XCTAssertTrue(show.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        capture("invitation_1")
        show.tap()
        Thread.sleep(forTimeInterval: 0.5)
        capture("invitation_2")
        XCTAssertTrue(app.scrollViews["ink_journal"].waitForExistence(timeout: 20))
        flipTheSwitch(to: "0")
    }

    /// The last walk was made in the rain, and one of them a year ago today.
    func testWhatStaysOnPathAndTheHouseAtTheEnd() {
        launch("light")
        let land = app.scrollViews["ink_journal"], house = app.buttons["ink_doorstep"]
        for _ in 0..<40 where !house.isHittable { land.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 7)
        capture("path_7_house")
        house.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'ink_year_'")).firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        capture("path_7_year")
        app.swipeLeft()
        XCTAssertTrue(app.buttons["ink_years_share"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<30 where !app.buttons["ink_years_share"].isEnabled { Thread.sleep(forTimeInterval: 1) }
        capture("path_7_year_next")
        app.buttons["ink_years_close"].tap()
        XCTAssertTrue(house.waitForExistence(timeout: 5))
        land.pinch(withScale: 0.4, velocity: -1.5)
        XCTAssertTrue(app.buttons["ink_years_close"].waitForExistence(timeout: 5), "two fingers that come together show the year, too")
        app.buttons["ink_years_close"].tap()
        tapTab("Path")
        let remembered = app.buttons["ink_remembered"]
        XCTAssertTrue(remembered.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 3)
        capture("path_8_rain")
        remembered.tap()
        XCTAssertTrue(app.buttons["ink_whole_walk"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("path_9_remembered")
    }

    /// The widget in its three sizes, put on a home screen of its own.
    func testPathOnTheHomeScreen() {
        launch("system")
        // All of it is painted while the app is open.
        Thread.sleep(forTimeInterval: 25)
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for (number, size) in ["small", "medium", "large"].enumerated() {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
            let edit = home.buttons["Edit"].firstMatch
            XCTAssertTrue(edit.waitForExistence(timeout: 5))
            edit.tap()
            home.buttons["Add Widget"].firstMatch.tap()
            let search = home.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            search.tap()
            search.typeText("Pilgrim")
            let found = home.staticTexts["Pilgrim"].firstMatch
            XCTAssertTrue(found.waitForExistence(timeout: 10))
            found.tap()
            Thread.sleep(forTimeInterval: 2)
            for _ in 0..<number { home.swipeLeft() }
            Thread.sleep(forTimeInterval: 2)
            capture("home_gallery_\(size)")
            let screen = XCUIScreen.main.screenshot()
            try? screen.pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/pilgrim-screenshots/home_gallery_\(size).png"))
            home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch.tap()
            Thread.sleep(forTimeInterval: 2)
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 2)
        }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/pilgrim-screenshots/home_all.png"))
    }

    private func saveScreen(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/pilgrim-screenshots/\(name).png"))
    }

    /// After the test above, which leaves the widgets where they are.
    func testTheWidgetAnswersAndLetsTheWalkerGo() {
        launch("light")
        Thread.sleep(forTimeInterval: 12)
        XCUIDevice.shared.press(.home)
        // The made-up walks have one on this day a year ago, so the lake leads to it.
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard"), lake = home.buttons["A walk on this day in another year"].firstMatch
        XCTAssertTrue(lake.waitForExistence(timeout: 10))
        lake.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.buttons["ink_whole_walk"].waitForExistence(timeout: 15), "the lantern opens its walk")
        app.buttons["ink_close_walk"].tap()
        XCTAssertTrue(startWalk(prefix: "home_"))
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        saveScreen("home_away")
        app.activate()
        endWalk(app.buttons["End"].firstMatch)
        Thread.sleep(forTimeInterval: 4)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        saveScreen("home_back")
    }

    /// After the test that leaves the widgets where they are.
    func testWithoutInkTheWidgetIsPathToo() {
        launch("light", ink: false)
        Thread.sleep(forTimeInterval: 4)
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(home.buttons["Touch the water"].firstMatch.waitForExistence(timeout: 15), "the land that comes with the app, without anybody's lantern")
        Thread.sleep(forTimeInterval: 2)
        saveScreen("home_plain")
    }

    func testTheWayToTheWidgetIsInSettings() {
        launch("light")
        tapTab("Settings")
        let row = app.buttons["ink_home_row"].firstMatch
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        capture("home_row")
        row.tap()
        XCTAssertTrue(app.staticTexts["Path on your home screen"].waitForExistence(timeout: 5))
        for number in 0..<3 {
            Thread.sleep(forTimeInterval: number == 0 ? 6 : 5)
            capture("home_guide_\(number)")
        }
        app.buttons["Done"].firstMatch.tap()
    }

    /// Locks the phone and lights the screen up again.
    private func lock() {
        let press = NSSelectorFromString("pressLockButton")
        XCUIDevice.shared.perform(press)
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.perform(press)
        Thread.sleep(forTimeInterval: 2)
    }

    /// The simulator moves at walking speed, or faster when the script says so. Then there are more scenes than the house.
    func testAWalkIsAScrollOnTheLockScreen() {
        launch("light")
        XCTAssertTrue(startWalk(prefix: "scroll_"))
        Thread.sleep(forTimeInterval: 4)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 5)
        saveScreen("scroll_island")
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.6)
        Thread.sleep(forTimeInterval: 1)
        saveScreen("scroll_island_open")
        lock()
        Thread.sleep(forTimeInterval: 12)
        saveScreen("scroll_lock")
        app.activate()
        Thread.sleep(forTimeInterval: 2)
        let meditate = app.buttons["Meditate"].firstMatch, done = app.buttons["Done"].firstMatch
        if !meditate.isHittable { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))) }
        for _ in 0..<3 where !done.exists {
            meditate.tap()
            _ = done.waitForExistence(timeout: 4)
        }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        saveScreen("scroll_island_sitting")
        lock()
        Thread.sleep(forTimeInterval: 16)
        saveScreen("scroll_lock_sitting")
        app.activate()
        // A touch while the phone is still opening is lost.
        Thread.sleep(forTimeInterval: 3)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 15), "and then the walk goes on")
        let end = app.buttons["End"].firstMatch
        for _ in 0..<20 where !(end.exists && end.isHittable) { Thread.sleep(forTimeInterval: 1) }
        endWalk(end)
        lock()
        Thread.sleep(forTimeInterval: 6)
        saveScreen("scroll_home")
    }

    private func sit(on paper: String, ink: Bool = true, _ look: () -> Void) {
        launch(paper, ink: ink)
        XCTAssertTrue(startWalk(prefix: "sit_"))
        app.buttons["Meditate"].firstMatch.tap()
        look()
        app.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        capture("sit_\(paper)_done")
        let end = app.buttons["End"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 15), "and the walk goes on")
        endWalk(end)
        Thread.sleep(forTimeInterval: 3)
    }

    func testSittingByOnesOwnWater() {
        sit(on: "light") {
            let moon = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'The moon on the water'")).firstMatch
            XCTAssertTrue(moon.waitForExistence(timeout: 5))
            capture("sit_light_0")
            for number in 1...4 {
                Thread.sleep(forTimeInterval: 3)
                capture("sit_light_\(number)")
            }
            XCTAssertTrue((moon.value as? String ?? "").hasPrefix("By the water of"), "a walk of one's own, and which one")
        }
    }

    /// The circle stays in the middle of its rings, as before there was Ink.
    func testSittingWithoutInkIsAsItWas() {
        sit(on: "light", ink: false) {
            let circle = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Breathing circle'")).firstMatch
            XCTAssertTrue(circle.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 3)
            capture("sit_without_ink")
            XCTAssertGreaterThan(circle.frame.midY, app.frame.height * 0.25)
            XCTAssertLessThan(circle.frame.midY, app.frame.height * 0.55)
        }
    }

    func testSittingUnderTheStars() {
        sit(on: "constellation") {
            Thread.sleep(forTimeInterval: 10)
            capture("sit_stars")
        }
    }

    func testPathInOtherLights() {
        launch("dark")
        tapTab("Path")
        Thread.sleep(forTimeInterval: 3)
        capture("path_6_dark")
        app.buttons["honor"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("path_7_dark_honor")
    }

    func testPathInTheLargestText() {
        launch("constellation", textSize: "AccessibilityXXXL")
        tapTab("Path")
        Thread.sleep(forTimeInterval: 3)
        capture("path_8_stars_large")
        XCTAssertTrue(app.buttons["start_walk_button"].isHittable)
    }

    func testSettingsAreAnInkPageAndTheThemesArePictures() {
        launch("light", ink: false)
        flipTheSwitch(to: "1")
        Thread.sleep(forTimeInterval: 2.5)
        capture("settings_1_ink")
        let dark = app.buttons["ink_theme_dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5), "the themes are chosen by their pictures")
        dark.tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(dark.isSelected)
        capture("settings_2_dark")
        app.buttons["ink_theme_light"].tap()
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 1.5)
        capture("settings_3_top")
        flipTheSwitch(to: "0")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.buttons["ink_theme_dark"].exists)
        capture("settings_4_off")
    }
}
