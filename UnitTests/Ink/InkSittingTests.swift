import XCTest
@testable import Pilgrim

final class InkSittingTests: XCTestCase {
    private let moon = 330

    private func walk(_ day: Int, _ latitude: Double?, _ longitude: Double?, line: EmakiLine? = EmakiWalks.loop) -> EmakiWalk {
        EmakiWalks.walk(EmakiWalks.hour(12, day: day, of: moon), latitude: latitude, longitude: longitude) { $0.line = line }
    }

    // MARK: - Which water

    func testTheClosestRoundWalkIsTheWater() {
        let walks = [walk(1, 40, 0), walk(2, 41, 0), walk(3, 45, 0)]
        XCTAssertEqual(InkSitting.water(of: walks, near: (40.8, 0))?.id, walks[1].id)
    }

    func testAStreamIsTooNarrowForAMoon() {
        let walks = [walk(1, 45, 0), walk(2, 40, 0, line: EmakiWalks.line), walk(3, 40, 0, line: nil)]
        XCTAssertEqual(InkSitting.water(of: walks, near: (40, 0))?.id, walks[0].id)
        XCTAssertNil(InkSitting.water(of: Array(walks.dropFirst()), near: (40, 0)))
        XCTAssertNil(InkSitting.water(of: [], near: nil))
    }

    func testAnArchivedWalkIsNobodysWater() {
        var gone = walk(1, 40, 0)
        gone.isReleased = true
        XCTAssertNil(InkSitting.water(of: [gone], near: (40, 0)))
    }

    func testWithoutAPlaceItIsTheLatest() {
        let walks = [walk(1, 40, 0), walk(2, 50, 0)]
        XCTAssertEqual(InkSitting.water(of: walks, near: nil)?.id, walks[1].id)
        XCTAssertEqual(InkSitting.water(of: [walk(1, nil, nil), walks[0]], near: (40, 0))?.id, walks[0].id)
    }

    func testTheSameRoadAgainIsTheLatestWalkOnIt() {
        let walks = [walk(1, 40, 0), walk(2, 40.0001, 0)]
        XCTAssertEqual(InkSitting.water(of: walks, near: (40, 0))?.id, walks[1].id)
    }

    func testTheDateLineIsNoDistance() {
        let walks = [walk(1, 0, 179.9), walk(2, 0, 170)]
        XCTAssertEqual(InkSitting.water(of: walks, near: (0, -179.9))?.id, walks[0].id)
    }

    // MARK: - Where things are

    /// On the iPhone SE and on tall phones alike.
    func testTheMoonLiesOnTheWaterAndTheWordsBelowIt() {
        for tall in [1779.0, 2174] {
            for route in [nil, EmakiWalks.loop?.route] {
                let sitting = InkSitting(paper: .light, tall: tall, dayOfYear: 200, sunElevation: 20, route: route)
                let xs = sitting.shore.map { Double($0.x) }, ys = sitting.shore.map { Double($0.y) }
                XCTAssertTrue((xs.min()!...xs.max()!).contains(sitting.moon.x))
                XCTAssertTrue((ys.min()!...ys.max()!).contains(sitting.moon.y))
                XCTAssertGreaterThan(sitting.moon.radius, 60)
                XCTAssertGreaterThan(sitting.words, ys.max()!)
                XCTAssertLessThan(sitting.words, tall - 380, "room for the time and Done")
            }
        }
    }

    /// The middle of a bent lake may be land.
    func testTheMoonFindsTheWidestWaterOfABentLake() {
        let outer = (0...40).map { Double($0) / 40 * 1.5 * .pi }, inner = outer.reversed()
        let route = outer.map { [0.5 + 0.5 * cos($0), 0.5 + 0.5 * sin($0)] } + inner.map { [0.5 + 0.2 * cos($0), 0.5 + 0.2 * sin($0)] }
        let sitting = InkSitting(paper: .light, tall: 2174, dayOfYear: 200, sunElevation: 20, route: route), path = CGMutablePath()
        path.addLines(between: sitting.shore)
        XCTAssertTrue(path.contains(CGPoint(x: sitting.moon.x, y: sitting.moon.y)))
    }

    // MARK: - The light

    func testOnlyAnotherLightIsWorthAnotherPainting() {
        func sitting(_ sun: Double) -> InkSitting { InkSitting(paper: .light, tall: 2174, dayOfYear: 200, sunElevation: sun, route: nil) }
        XCTAssertTrue(sitting(1).isAnotherLight(than: sitting(5)))
        XCTAssertFalse(sitting(1).isAnotherLight(than: sitting(2)))
        XCTAssertFalse(sitting(50).isAnotherLight(than: sitting(35)), "at noon nobody sees it")
        XCTAssertFalse(sitting(-50).isAnotherLight(than: sitting(-30)), "nor at midnight")
    }

    // MARK: - The breath

    func testTheMoonOpensWithTheBreath() {
        let breath = InkBreath(phase: .inhale, began: 100, lasts: 5)
        XCTAssertEqual(breath.open(at: 100), 0, accuracy: 0.001)
        XCTAssertEqual(breath.open(at: 102.5), 0.5, accuracy: 0.001)
        XCTAssertEqual(breath.open(at: 105), 1, accuracy: 0.001)
        XCTAssertEqual(breath.open(at: 300), 1, accuracy: 0.001, "it waits for the next turn")
        XCTAssertEqual(InkBreath(phase: .exhale, began: 100, lasts: 7).open(at: 107), 0, accuracy: 0.001)
        XCTAssertEqual(InkBreath(phase: .holdIn, began: 100, lasts: 7).open(at: 103), 1)
        XCTAssertEqual(InkBreath(phase: .holdOut, began: 100, lasts: 7).open(at: 103), 0)
    }

    /// Each rhythm as the screen runs it, without a jump where one part ends and the next begins.
    func testNoRhythmJumps() {
        for rhythm in BreathRhythm.all where !rhythm.isNone {
            let parts = [(BreathPhase.inhale, rhythm.inhale), (.holdIn, rhythm.holdIn), (.exhale, rhythm.exhale), (.holdOut, rhythm.holdOut)].filter { $0.1 > 0 }
            for (part, next) in zip(parts, parts.dropFirst() + parts.prefix(1)) {
                let end = InkBreath(phase: part.0, began: 0, lasts: part.1).open(at: part.1)
                XCTAssertEqual(end, InkBreath(phase: next.0, began: part.1, lasts: next.1).open(at: part.1), accuracy: 0.001, rhythm.name)
            }
        }
    }

    func testWithoutARhythmTheMoonLiesStill() {
        XCTAssertEqual(InkBreath.still.open(at: 3), InkBreath.still.open(at: 900))
        XCTAssertNil(InkBreath.still.ring(at: 3))
    }

    func testOneRingLeavesWithEachBreathOut() throws {
        let out = InkBreath(phase: .exhale, began: 100, lasts: 7)
        let early = try XCTUnwrap(out.ring(at: 101)), late = try XCTUnwrap(out.ring(at: 104))
        XCTAssertGreaterThan(late.reach, early.reach)
        XCTAssertLessThan(late.alpha, early.alpha)
        XCTAssertNil(out.ring(at: 100 + InkBreath.ringLasts))
        XCTAssertNil(InkBreath(phase: .inhale, began: 100, lasts: 5).ring(at: 101))
    }

    // MARK: - While somebody sits

    func testTheWaterSettlesInTenMinutes() {
        XCTAssertEqual(InkSettling.unrest(after: 0), 1)
        XCTAssertLessThan(InkSettling.unrest(after: 300), 0.6)
        XCTAssertEqual(InkSettling.unrest(after: 600), 0)
        XCTAssertEqual(InkSettling.unrest(after: 7200), 0)
        for strip in 0..<InkSettling.strips { XCTAssertEqual(InkSettling.shift(strip, at: 50, unrest: 0), 0) }
        XCTAssertGreaterThan(Set((0..<InkSettling.strips).map { InkSettling.shift($0, at: 50, unrest: 1) }).count, InkSettling.strips / 2)
    }

    func testWhatComesDownBelongsToTheSeason() {
        XCTAssertEqual([10, 100, 200, 300, 350].map { InkFall.kind(on: $0) }, [.snow, .petals, .fireflies, .leaves, .snow])
    }

    func testItComesDownOntoTheWaterAndFloatsAWhile() {
        let start = InkFall.at(0, number: 1), landed = InkFall.at(InkFall.falls, number: 1), floating = InkFall.at(InkFall.falls + 20, number: 1)
        XCTAssertLessThan(start.up, -300)
        XCTAssertEqual(landed.up, 0, accuracy: 1)
        XCTAssertEqual(floating.up, 0, accuracy: 1)
        XCTAssertGreaterThan(floating.alpha, 0.5)
        XCTAssertEqual(InkFall.at(InkFall.lasts, number: 1).alpha, 0, accuracy: 0.01)
    }

    // MARK: - The painting

    func testItIsPaintedInOnePieceAtAnyHeight() throws {
        for paper in InkPaper.allCases {
            let image = try XCTUnwrap(InkPainter.paint(InkSitting(paper: paper, tall: 1779, dayOfYear: 200, sunElevation: -20, route: EmakiWalks.loop?.route)))
            XCTAssertEqual([image.width, image.height], [1000, 1779])
        }
        XCTAssertNotNil(InkPainter.reflection())
    }
}

@MainActor
final class InkSittingPlaceTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private var clock = EmakiWalks.hour(12, day: 10, of: 334)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(334, count: 3) { walk, _ in walk.line = EmakiWalks.loop }
    }

    override func tearDown() async throws { fakes.files.clean() }

    private var whilePausing: (InkSittingPlace) -> Void = { _ in }

    private func place(_ studio: EmakiStudio) -> InkSittingPlace {
        var place: InkSittingPlace?
        let made = InkSittingPlace(near: (40, 0), studio: studio, now: { self.clock }, pause: { _ in if let place { self.whilePausing(place) } })
        place = made
        return made
    }

    /// The studio rests for the length of a walk, and this is the one thing it gets up for.
    func testItIsPaintedDuringAWalk() async {
        let studio = fakes.studio()
        studio.isResting = true
        let place = place(studio)
        await place.open(on: .light, tall: 2174)
        XCTAssertNotNil(place.image)
        XCTAssertNotNil(place.walker)
        XCTAssertEqual(place.walkedAt, fakes.walks[2].start)
        XCTAssertTrue(studio.isResting)
        let page = await studio.image(of: InkSitting(paper: .light, tall: 2174, dayOfYear: 200, sunElevation: 20, route: nil).land, window: 0)
        XCTAssertNil(page, "everything else still waits")
    }

    func testBeforeTheFirstRoundWalkThereIsAPondWithoutADate() async {
        fakes.walks = []
        let place = place(fakes.studio())
        await place.open(on: .dark, tall: 2174)
        XCTAssertNotNil(place.image)
        XCTAssertNil(place.walkedAt)
    }

    func testAPaintingThatFailsLeavesTheMoonOnPaper() async {
        fakes.fails = true
        let place = place(fakes.studio())
        await place.open(on: .light, tall: 2174)
        XCTAssertNil(place.image)
        XCTAssertNotNil(place.moon)
        XCTAssertNotNil(place.sitting, "the breath needs a place all the same")
    }

    /// The phone may go dark at the very moment somebody sits down.
    func testAReadingThatIsCutShortIsDoneAgain() async {
        fakes.readingTimes = [1: .seconds(5)]
        let place = place(fakes.studio()), first = Task { await place.open(on: .light, tall: 2174) }
        while fakes.readings == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        first.cancel()
        await first.value
        await place.open(on: .dark, tall: 2174)
        XCTAssertEqual(place.walkedAt, fakes.walks[2].start, "their own water, and not the pond")
        XCTAssertNotNil(place.image)
    }

    func testAPaintingForThePaperBeforeIsNotShown() async {
        clock = EmakiWalks.hour(16, day: 10, of: 334)
        let place = place(fakes.studio())
        await place.open(on: .light, tall: 2174)
        fakes.sittingTime = 0.3
        clock += 2 * 3600
        var fadings = 0
        whilePausing = { _ in fadings += 1 }
        let evening = Task { await place.look() }
        while fakes.sittings.count < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        await place.open(on: .dark, tall: 2174)
        await evening.value
        XCTAssertEqual(place.sitting?.paper, .dark)
        XCTAssertTrue(place.isDark)
        XCTAssertEqual(fadings, 0, "the dark one is the first on its paper, and nothing fades over into it")
        XCTAssertEqual(fakes.sittings.map(\.paper), [.light, .light, .dark])
    }

    /// Light words on land that is still light could not be read.
    func testTheWordsTurnLightOnlyOnceTheLandIsDark() async {
        clock = EmakiWalks.hour(16.5, day: 10, of: 334)
        let place = place(fakes.studio())
        await place.open(on: .light, tall: 2174)
        XCTAssertFalse(place.isDark)
        var before: Bool?
        whilePausing = { before = $0.isDark }
        clock += 3 * 3600
        await place.look()
        XCTAssertEqual(before, false, "while the land still fades")
        XCTAssertTrue(place.isDark)
    }

    func testItFollowsTheEveningButNotEveryMinute() async {
        clock = EmakiWalks.hour(17, day: 10, of: 334)
        let place = place(fakes.studio())
        await place.open(on: .light, tall: 2174)
        XCTAssertEqual(fakes.sittings.count, 1)
        clock += 300
        await place.look()
        XCTAssertEqual(fakes.sittings.count, 1, "ten minutes at least")
        clock += 1500
        await place.look()
        XCTAssertEqual(fakes.sittings.count, 2)
        XCTAssertLessThan(fakes.sittings[1].sunElevation, fakes.sittings[0].sunElevation)
        await place.look()
        XCTAssertEqual(fakes.sittings.count, 2)
    }
}
