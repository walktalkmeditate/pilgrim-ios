import XCTest
@testable import Pilgrim

@MainActor
final class InkLandControllerTests: XCTestCase {
    private var fakes: [EmakiStudioFakes] = []
    private var window: UIWindow!

    override func setUp() async throws {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.isHidden = false
    }

    override func tearDown() async throws {
        window.rootViewController = nil
        window.isHidden = true
        fakes.forEach { $0.files.clean() }
    }

    private func shown(_ walks: [EmakiWalk], on side: InkLandController.Side = .journal) async throws -> (controller: InkLandController, land: InkLand) {
        let (controller, journal) = await opened(walks, on: side)
        return (controller, try XCTUnwrap(journal.land))
    }

    private func opened(_ walks: [EmakiWalk], on side: InkLandController.Side) async -> (controller: InkLandController, journal: InkJournal) {
        // Each studio paints one thing at a time, but two would not wait for each other.
        let fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = walks
        let journal = InkJournal(studio: fake.studio())
        await journal.open(now: EmakiWalks.day(20, of: 334))
        let controller = InkLandController(journal: journal, path: InkPath(journal: journal, studio: fake.studio()))
        controller.go(to: side, isSeen: false)
        window.rootViewController = controller
        window.layoutIfNeeded()
        return (controller, journal)
    }

    /// Before the first scroll, too.
    func testTheBranchKnowsTheWordsUnderItAsSoonAsTheJournalOpens() async throws {
        var lifts: Set<Double> = []
        for count in 4...9 {
            let (controller, land) = try await shown(EmakiWalks.moon(334, count: count) { walk, index in
                walk.line = index.isMultiple(of: 2) ? EmakiWalks.loop : nil
            })
            let unit = controller.view.bounds.width / EmakiCanvas.w
            // One screen of Path, and the clock, lie above the land.
            let top = window.bounds.height + window.safeAreaInsets.top
            let edge = land.height - (controller.scroll.contentOffset.y + controller.branch.bounds.height - top) / unit
            XCTAssertGreaterThan(controller.branch.bounds.height, 400)
            let words = land.words.filter { $0.right > InkBranch.reach }.map { $0.bottom - edge...$0.top - edge }
            XCTAssertEqual(controller.branch.wantedLift, InkBranch.lift(over: words) ?? 0, "\(count) walks")
            lifts.insert(controller.branch.wantedLift)
        }
        XCTAssertGreaterThan(lifts.count, 1, "at least one of these has words under the branch")
    }

    func testAfterAnotherTabItGoesOnFromWhereItWas() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 3)), branch = controller.branch
        branch.push(400)
        XCTAssertTrue(branch.isMoving)
        window.rootViewController = nil
        XCTAssertFalse(branch.isMoving, "nothing moves where nobody sees it")
        window.rootViewController = controller
        window.layoutIfNeeded()
        XCTAssertTrue(branch.isMoving, "or it would hang at a tilt")
    }

    func testPathIsTheFirstScreenAndTheJournalOneScreenDown() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8), on: .path)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0)
        XCTAssertTrue(controller.branch.isHidden, "the seal belongs to the Journal")
        controller.go(to: .journal, isSeen: false)
        XCTAssertEqual(controller.scroll.contentOffset.y, window.bounds.height, accuracy: 0.5)
        XCTAssertFalse(controller.branch.isHidden)
    }

    /// The system takes the land out of one tab before it puts it into the next, and just then the tab changes.
    func testTheRideWaitsUntilTheLandIsOnTheScreenAgain() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8), on: .path), end = window.bounds.height
        window.rootViewController = nil
        controller.go(to: .journal, isSeen: true)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0)
        window.rootViewController = controller
        window.layoutIfNeeded()
        var places: Set<CGFloat> = []
        for _ in 0..<300 where controller.scroll.contentOffset.y < end - 0.5 {
            try await Task.sleep(for: .milliseconds(10))
            places.insert(controller.scroll.contentOffset.y)
        }
        XCTAssertEqual(controller.scroll.contentOffset.y, end, accuracy: 0.5)
        XCTAssertGreaterThan(places.count, 10, "it is a way, and not a jump")
    }

    private func strolling(_ count: Int = 20) async throws -> InkLandController {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: count) { walk, _ in (walk.line, walk.talkMinutes) = (EmakiWalks.loop, 3) })
        controller.calm.isOnScreen = true
        controller.stroller.begin()
        return controller
    }

    private func assertAtRest(_ controller: InkLandController, _ why: String) {
        XCTAssertNil(controller.stroller.stroll, why)
        XCTAssertNil(controller.ride, why)
        XCTAssertFalse(controller.stroller.voice.isSpeaking, why)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled, why)
        XCTAssertTrue(controller.words.isUserInteractionEnabled, why)
    }

    func testTheWalkerWalksIntoThePastAndTheScreenStaysAwake() async throws {
        let controller = try await strolling(), before = controller.scroll.contentOffset.y
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
        XCTAssertFalse(controller.words.isUserInteractionEnabled, "the touch that stops them opens no walk")
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertGreaterThan(controller.scroll.contentOffset.y, before + 8)
        controller.stroller.stop()
        assertAtRest(controller, "stopped")
        XCTAssertEqual(controller.side, .journal)
    }

    /// Each of these must leave nothing running behind.
    func testEverythingThatTakesTheLandAwayEndsTheStroll() async throws {
        let ways: [(String, (InkLandController) -> Void)] = [
            ("a finger", { $0.isTouched = { true } }), ("a pull", { $0.scrollViewWillBeginDragging($0.scroll) }),
            ("another tab", { $0.go(to: .path, isSeen: false) }), ("an opened walk", { $0.calm.cover(.openedWalk, true) }),
            ("the app is left", { $0.calm.isInFront = false }), ("a walk begins", { $0.calm.isWalking = true }), ("off the screen", { $0.calm.isOnScreen = false })
        ]
        for (why, end) in ways {
            let controller = try await strolling()
            try await Task.sleep(for: .milliseconds(80))
            XCTAssertNotNil(controller.stroller.stroll, why)
            end(controller)
            try await Task.sleep(for: .milliseconds(120))
            assertAtRest(controller, why)
        }
    }

    func testTheStrollEndsAtTheHouse() async throws {
        let controller = try await strolling(3), scroll = controller.scroll
        controller.stroller.stop()
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height - 6
        controller.stroller.begin()
        for _ in 0..<150 where controller.stroller.stroll != nil { try await Task.sleep(for: .milliseconds(20)) }
        assertAtRest(controller, "nobody goes on below the house")
    }

    func testWhatWasSaidIsReadWhereItWasSaid() async throws {
        let controller = try await strolling()
        controller.stroller.stop()
        controller.stroller.isAllowed = { false }
        var asked: [UUID] = []
        controller.stroller.recordings = { asked.append($0); return [("", 12, "The ice is gone from the lake.")] }
        controller.stroller.begin()
        for _ in 0..<400 where asked.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(asked.count, 1)
        let label = try XCTUnwrap(controller.scroll.subviews.compactMap { $0 as? UILabel }.first { $0.text == "The ice is gone from the lake." })
        XCTAssertGreaterThan(label.frame.height, 10)
        controller.stroller.stop()
    }

    func testHoldingTheWalkerTakesTheirHatOffAndLettingGoTooSoonPutsItBack() async throws {
        let controller = try await strolling()
        controller.stroller.stop()
        controller.stroller.greet()
        for _ in 0..<100 where !controller.stroller.greeting.isUnderstood { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(controller.stroller.greeting.isUnderstood)
        controller.stroller.stop()
        XCTAssertEqual(controller.stroller.greeting.amount, 0)
        assertAtRest(controller, "let go")
    }

    func testLetGoTheLandGoesToTheNextWalkFromTheSamePlace() async throws {
        let (controller, land) = try await shown(EmakiWalks.moon(334, count: 19) { walk, index in
            walk.line = [0, 14, 17].contains(index) ? EmakiWalks.loop : nil
        }), lake = land.places[17]
        controller.calm.isOnScreen = true
        // Without a scene nothing is drawn, and every animation is over at once.
        window.windowScene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
        window.layoutIfNeeded()
        controller.stroller.listen(to: lake)
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertFalse(controller.stroller.answers.rings.layer.sublayers?.isEmpty ?? true)
        func isShown(_ place: InkLand.Place) -> Bool {
            (controller.scroll.contentOffset.y...controller.scroll.contentOffset.y + window.bounds.height).contains(controller.y(place.up))
        }
        for older in [14, 0] {
            controller.stroller.follow(land.places[older == 14 ? 17 : 14])
            for _ in 0..<250 where controller.ride != nil || !isShown(land.places[older]) { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertTrue(isShown(land.places[older]), "\(older)")
        }
        try await wait(3)
        XCTAssertNil(controller.ride)
        XCTAssertTrue(controller.stroller.answers.rings.layer.sublayers?.isEmpty ?? true, "every ring goes by itself")
    }

    /// Nobody should find out by their battery, or in a quiet train.
    func testTheLandSoundsOnlyWhileItMovesAndOnlyWhereItMay() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 12) { walk, _ in walk.line = EmakiWalks.loop }), ambience = controller.ambience
        let drop = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).wav")
        try InkDrop.file(0).write(to: drop)
        defer { try? FileManager.default.removeItem(at: drop) }
        ambience.file = { _ in drop }
        ambience.isAllowed = { false }
        controller.glide(to: 1400) {}
        try await wait(0.4)
        XCTAssertNil(ambience.clock)
        XCTAssertNil(ambience.player)
        ambience.isAllowed = { true }
        try await wait(0.5)
        XCTAssertNotNil(ambience.player)
        XCTAssertLessThan(ambience.player?.volume ?? 1, 0.14)
        for _ in 0..<400 where ambience.clock != nil { try await wait(0.02) }
        XCTAssertNil(ambience.clock)
        XCTAssertNil(ambience.player)
        try await wait(0.2)
        XCTAssertFalse(AudioSessionCoordinator.shared._test_isConsumerActive("inkLand"))
        ambience.drip(2)
        try await wait(0.2)
        XCTAssertTrue(AudioSessionCoordinator.shared._test_isConsumerActive("inkDrop"))
        for _ in 0..<150 where ambience.clock != nil { try await wait(0.02) }
        try await wait(0.2)
        XCTAssertFalse(AudioSessionCoordinator.shared._test_isConsumerActive("inkDrop"), "a drop puts away what it needed, too")
        controller.glide(to: 2600) {}
        try await wait(0.5)
        XCTAssertNotNil(ambience.player)
        controller.calm.isInFront = false
        XCTAssertNil(ambience.player)
        XCTAssertNil(ambience.clock)
    }

    func testAtDuskTheWordLightsItsWalksAndByDayNothingIsLeft() async throws {
        let (controller, land) = try await shown(EmakiWalks.moon(334, count: 19) { walk, index in walk.intention = [0, 9, 17].contains(index) ? "for mother" : nil })
        controller.calm.isOnScreen = true
        let asker = controller.asker
        asker.said = { [:] }
        asker.recurring = { ["mother"] }
        asker.toggle()
        XCTAssertTrue(asker.isDusk)
        for _ in 0..<200 where asker.asking == nil { try await wait(0.01) }
        asker.ask("mother")
        XCTAssertEqual(asker.lights.map(\.place.walk.id), [0, 9, 17].map { land.places[$0].walk.id })
        func lamps() -> [InkLamp] { asker.lamps.subviews.compactMap { $0 as? InkLamp }.filter(\.isUserInteractionEnabled) }
        XCTAssertEqual(lamps().count, 3)
        var opened: UUID?
        controller.onOpenWalk = { opened = $0 }
        lamps()[0].sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, land.places[17].walk.id, "the nearest is the first")
        controller.stroller.begin()
        XCTAssertNil(controller.stroller.stroll, "nobody sets off in the dark")
        asker.ask("father")
        XCTAssertTrue(lamps().isEmpty)
        controller.go(to: .path, isSeen: false)
        XCTAssertFalse(asker.isDusk, "Path is never at dusk")
        XCTAssertNil(asker.asking, "nothing that was read is kept")
        try await wait(1.8)
        XCTAssertTrue(asker.front.isHidden)
        XCTAssertTrue(asker.lamps.subviews.isEmpty)
        XCTAssertEqual(controller.words.alpha, 1, accuracy: 0.01)
    }

    /// Near the house the land lies still and the walker goes on alone.
    func testNextLightLeavesNobodyOut() async throws {
        let (controller, land) = try await shown(EmakiWalks.moon(334, count: 6) { walk, _ in walk.intention = "for mother" })
        controller.calm.isOnScreen = true
        let asker = controller.asker
        asker.said = { [:] }
        asker.recurring = { [] }
        asker.toggle()
        for _ in 0..<200 where asker.asking == nil { try await wait(0.01) }
        asker.ask("mother")
        var seen: [Double] = []
        for _ in 0..<6 {
            for _ in 0..<200 where controller.ride != nil { try await wait(0.02) }
            try await wait(0.05)
            seen.append(try XCTUnwrap(controller.lookingUp))
            asker.goOn()
        }
        let first = try XCTUnwrap(land.places.firstIndex { abs($0.up - seen[0]) < 1 }), order = (0..<6).map { land.places[(first - $0 + 6) % 6].up }
        XCTAssertEqual(seen, order)
        asker.day()
    }

    /// What lies over the land for the evening must not take the touches of the day.
    func testByDayATouchReachesTheWalkAndTheHouse() async throws {
        let (controller, land) = try await shown(EmakiWalks.moon(334, count: 2) { walk, _ in walk.line = EmakiWalks.loop })
        func touched(_ x: Double, _ up: Double) -> UIView? {
            controller.scroll.hitTest(CGPoint(x: x * controller.scale, y: controller.y(up)), with: nil)
        }
        for place in land.places { XCTAssertTrue(touched(place.x, place.up) is InkWalkSign) }
        let door = try XCTUnwrap(land.door)
        controller.scroll.contentOffset.y = controller.scroll.contentSize.height - controller.scroll.bounds.height
        XCTAssertTrue(touched(door.x, door.up + 60) is InkDoorSign)
    }

    /// Somebody may change their mind while the mist is closing.
    func testAJumpBehindTheMistGivesWayToAnotherTab() async throws {
        let (controller, land) = try await shown((0..<3).flatMap { moon in EmakiWalks.moon(332 + moon, count: 18) })
        controller.calm.isOnScreen = true
        controller.fade(to: land.places[2].up)
        try await wait(0.1)
        controller.go(to: .path, isSeen: false)
        try await wait(1)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0, "Path is Path, and not the land of last year")
    }

    func testWithoutWalksThereIsOnlyPath() async {
        let (controller, _) = await opened([], on: .path)
        XCTAssertEqual(controller.scroll.contentSize.height, window.bounds.height)
        controller.go(to: .journal, isSeen: true)
        XCTAssertNil(controller.ride, "there is nowhere to go")
    }

    func testANewWalkMovesNobody() async throws {
        let walks = EmakiWalks.moon(334, count: 16), fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = Array(walks.prefix(15))
        let studio = fake.studio(), journal = InkJournal(studio: studio), controller = InkLandController(journal: journal, path: InkPath(journal: journal, studio: studio))
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.go(to: .journal, isSeen: false)
        window.rootViewController = controller
        window.layoutIfNeeded()
        controller.scroll.contentOffset.y = 1100
        let before = try XCTUnwrap(journal.land).height
        fake.walks = walks
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.view.setNeedsLayout()
        window.layoutIfNeeded()
        let grown = try XCTUnwrap(journal.land).height - before
        XCTAssertGreaterThan(grown, 100)
        XCTAssertEqual(controller.scroll.contentOffset.y, 1100 + grown * window.bounds.width / EmakiCanvas.w, accuracy: 1)
    }

    private func wait(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

    /// A ride that nobody stops goes on until the app ends, and pulls the land back wherever a finger takes it.
    func testATouchStopsTheRideForGoodAndLettingGoTakesItUpAgain() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 12), on: .path), end = window.bounds.height
        var isTouched = false
        controller.isTouched = { isTouched }
        var arrivals: [InkLandController.Side] = []
        controller.onArrive = { arrivals.append($0) }
        controller.go(to: .journal, isSeen: true)
        for _ in 0..<200 where controller.scroll.contentOffset.y < end * 0.6 { try await wait(0.005) }
        isTouched = true
        try await wait(0.1)
        let held = controller.scroll.contentOffset.y
        XCTAssertGreaterThan(held, 0)
        XCTAssertLessThan(held, end)
        try await wait(0.9)
        XCTAssertEqual(controller.scroll.contentOffset.y, held, "it lies still under the finger")
        isTouched = false
        try await wait(1.3)
        XCTAssertEqual(controller.scroll.contentOffset.y, end, accuracy: 0.5)
        XCTAssertNil(controller.ride)
        XCTAssertEqual(arrivals, [])
        controller.scroll.contentOffset.y = end + 400
        try await wait(0.2)
        XCTAssertEqual(controller.scroll.contentOffset.y, end + 400, "no ride is left that would pull it back")
        // Stopped soon after it set off, it goes back, and the tab with it.
        controller.scroll.contentOffset.y = 0
        controller.go(to: .journal, isSeen: true)
        for _ in 0..<200 where controller.scroll.contentOffset.y < end * 0.1 { try await wait(0.005) }
        isTouched = true
        try await wait(0.1)
        isTouched = false
        try await wait(1.2)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0, accuracy: 0.5)
        XCTAssertEqual(arrivals, [.path])
    }

    func testAnotherTabWhileTheMistIsClosingWins() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 26)), end = window.bounds.height
        controller.scroll.contentOffset.y = end * 4
        var arrivals: [InkLandController.Side] = []
        controller.onArrive = { arrivals.append($0) }
        controller.go(to: .path, isSeen: true)
        XCTAssertNil(controller.ride, "from far down there is mist")
        controller.go(to: .journal, isSeen: true)
        try await wait(1)
        XCTAssertGreaterThanOrEqual(controller.scroll.contentOffset.y, end)
        XCTAssertEqual(arrivals, [])
    }

    /// The side changes only when the land has come to rest, and photos may be seen before that.
    func testANewLandDoesNotThrowAnybodyBackToPath() async throws {
        let walks = EmakiWalks.moon(334, count: 16), fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = Array(walks.prefix(15))
        let studio = fake.studio(), journal = InkJournal(studio: studio), controller = InkLandController(journal: journal, path: InkPath(journal: journal, studio: studio))
        await journal.open(now: EmakiWalks.day(20, of: 334))
        window.rootViewController = controller
        window.layoutIfNeeded()
        XCTAssertEqual(controller.side, .path)
        controller.scroll.contentOffset.y = 1500
        fake.walks = walks
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.view.setNeedsLayout()
        window.layoutIfNeeded()
        XCTAssertGreaterThan(controller.scroll.contentOffset.y, 1500)
    }

    func testThePaintingOfAForgottenWalkLeavesTheScreen() async throws {
        let fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = EmakiWalks.moon(334, count: 4)
        let studio = fake.studio(), journal = InkJournal(studio: studio), path = InkPath(journal: journal, studio: studio), controller = InkLandController(journal: journal, path: path)
        path.use(.light)
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.choicesTop = 450
        window.rootViewController = controller
        window.layoutIfNeeded()
        // On a busy Mac the walker alone takes seconds.
        for _ in 0..<3000 where path.images.count < 3 || controller.painting.subviews.isEmpty { try await wait(0.01) }
        XCTAssertFalse(controller.painting.subviews.isEmpty)
        fake.whilePainting = { Thread.sleep(forTimeInterval: 1) }
        fake.shelf.forget(walksFrom: [EmakiWalks.day(1, of: 334)])
        try await wait(0.5)
        XCTAssertTrue(controller.painting.subviews.isEmpty)
    }

    /// A clock that runs on would empty the battery of somebody on a long way.
    func testNothingMovesWhenNobodyLooks() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8))
        try await wait(0.3)
        XCTAssertNotNil(controller.beat)
        let changes: [(inout InkCalm) -> Void] = [
            { $0.isWalking = true }, { $0.isInFront = false }, { $0.isStill = true }, { $0.isSaving = true }, { $0.lastTouch = CACurrentMediaTime() - 61 }
        ]
        for change in changes {
            let before = controller.calm
            change(&controller.calm)
            try await wait(1.4)
            XCTAssertNil(controller.beat)
            controller.branch.breeze()
            XCTAssertFalse(controller.branch.isMoving, "and there is no wind either")
            controller.calm = before
            // Coming back is enough. Only a phone that was put down has to be touched.
            if controller.beat == nil { controller.calm.lastTouch = CACurrentMediaTime() }
            XCTAssertNotNil(controller.beat, "and it goes on afterward")
            try await wait(0.3)
        }
        window.rootViewController = nil
        try await wait(1.4)
        XCTAssertNil(controller.beat)
    }

    func testWhoeverComesBackAfterAWhileFindsItMoving() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8))
        try await wait(0.3)
        controller.calm.cover(.openedWalk, true)
        try await wait(1.4)
        controller.calm.lastTouch = CACurrentMediaTime() - 300
        XCTAssertNil(controller.beat)
        controller.calm.cover(.openedWalk, false)
        XCTAssertNotNil(controller.beat)
    }

    func testARideEndsWithItsOwner() async throws {
        var steps = 0
        var owner: NSObject? = NSObject()
        let ride = InkRide(for: .infinity, of: owner!) { _ in steps += 1 }
        try await wait(0.2)
        XCTAssertGreaterThan(steps, 0)
        owner = nil
        try await wait(0.1)
        let last = steps
        try await wait(0.2)
        XCTAssertEqual(steps, last)
        ride.stop()
    }

    /// Nothing may stay over the app, whatever happens while the ink runs.
    func testTheInkOverThePageGoesAway() async throws {
        let key = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        let usual = key.subviews.count
        var changes = 0
        InkSwitch.turn(isOn: true, at: CGPoint(x: 200, y: 300)) { changes += 1 }
        XCTAssertEqual(key.subviews.count, usual + 1)
        InkSwitch.turn(isOn: false, at: CGPoint(x: 200, y: 300)) { changes += 1 }
        XCTAssertEqual(key.subviews.count, usual + 1, "the second takes the place of the first")
        XCTAssertEqual(changes, 2)
        try await wait(2)
        XCTAssertEqual(key.subviews.count, usual)
        InkSwitch.turn(isOn: true, at: .zero) {}
        InkSwitch.finish()
        XCTAssertEqual(key.subviews.count, usual)
    }
}
