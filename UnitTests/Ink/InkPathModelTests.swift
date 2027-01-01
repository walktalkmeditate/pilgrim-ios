import XCTest
@testable import Pilgrim

@MainActor
final class InkPathModelTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private var now = EmakiWalks.hour(12, day: 20, of: 334)
    private let room = InkToday.Room(stand: 1560, foot: 2174, clock: 154)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(334, count: 4) { walk, _ in walk.line = EmakiWalks.loop }
    }

    override func tearDown() async throws { fakes.files.clean() }

    private func made() -> (path: InkPath, journal: InkJournal) {
        let studio = fakes.studio(), journal = InkJournal(studio: studio)
        return (InkPath(journal: journal, studio: studio, now: { [unowned self] in now }), journal)
    }

    /// Long enough for a busy machine that paints the walker without any optimization.
    private func wait(_ until: () -> Bool) async throws {
        for _ in 0..<3000 where !until() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(until())
    }

    private func opened() async throws -> (path: InkPath, journal: InkJournal) {
        let (path, journal) = made()
        path.use(.light)
        path.fit(room)
        await journal.open(now: now)
        path.refresh()
        try await wait { path.images.count == 3 }
        return (path, journal)
    }

    func testNothingIsPaintedWhileTheWalksAreRead() async throws {
        let (path, _) = made()
        path.use(.light)
        path.fit(room)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 0)
        XCTAssertNil(path.today)
    }

    func testWhatIsChosenIsPaintedFirst() async throws {
        let (path, journal) = made()
        path.mode = .honor
        path.use(.light)
        path.fit(room)
        await journal.open(now: now)
        path.refresh()
        try await wait { path.images.count == 3 }
        XCTAssertEqual(fakes.windows.map(\.today.mode), [.honor, .honor, .wander, .wander, .seek, .seek])
        XCTAssertEqual(path.images[.honor]?.count, 2)
    }

    /// The app counts the walker's own walk, too.
    func testSomebodyElseIsOutForAnHour() async throws {
        let (path, journal) = try await opened()
        let own = try XCTUnwrap(journal.roll?.book.walks.last?.end)
        path.look(for: nil)
        XCTAssertFalse(path.isSomeoneOut)
        path.look(for: now.addingTimeInterval(-1800))
        XCTAssertTrue(path.isSomeoneOut)
        path.look(for: now.addingTimeInterval(-3700))
        XCTAssertFalse(path.isSomeoneOut)
        now = own.addingTimeInterval(600)
        path.look(for: own.addingTimeInterval(20))
        XCTAssertFalse(path.isSomeoneOut)
        path.look(for: own.addingTimeInterval(-1500))
        XCTAssertTrue(path.isSomeoneOut)
        // They have just come home, and the land does not know it yet.
        now = own.addingTimeInterval(7200)
        path.look(for: own.addingTimeInterval(7100), own: own.addingTimeInterval(7090))
        XCTAssertFalse(path.isSomeoneOut)
        path.look(for: own.addingTimeInterval(4000))
        XCTAssertTrue(path.isSomeoneOut)
        now = own
        path.look(for: own.addingTimeInterval(-1500))
        XCTAssertTrue(path.isSomeoneOut)
        // The next look at the clock puts it out.
        now = own.addingTimeInterval(4000)
        path.refresh()
        XCTAssertFalse(path.isSomeoneOut)
    }

    func testAnotherChoiceIsThereAtOnce() async throws {
        let (path, _) = try await opened()
        path.mode = .seek
        XCTAssertEqual(path.today?.mode, .seek)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 6, "all three were painted before")
    }

    func testTheQuoteGoesWithTheChoice() {
        let (path, _) = made()
        for mode in [WalkMode.seek, .honor, .wander] {
            path.mode = mode
            XCTAssertTrue(mode.quotes.map { $0.replacingOccurrences(of: "\n", with: " ") }.contains(path.quote), path.quote)
        }
    }

    func testItIsPaintedAgainOnlyForAnotherLight() async throws {
        let (path, _) = try await opened()
        now += 60
        path.refresh()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 6)
        now += 8 * 3600
        path.refresh()
        try await wait { fakes.windows.count == 12 }
    }

    /// The water of a walk that was released must not stay on the screen.
    func testAForgottenWalkTakesThePaintingWithIt() async throws {
        let (path, _) = try await opened()
        fakes.shelf.forget(walksFrom: [now])
        try await wait { path.images.isEmpty }
    }

    /// Settings may be opened before the evening is painted.
    func testWhatWasInterruptedIsPaintedLater() async throws {
        let (path, _) = try await opened()
        now += 8 * 3600
        path.refresh()
        path.rest()
        let before = fakes.windows.count
        path.refresh()
        try await wait { fakes.windows.count >= before + 6 }
        try await wait { path.shown?.sunElevation == path.today?.sunElevation }
    }

    func testDuringAWalkNothingIsPaintedAndAfterwardItIs() async throws {
        let studio = fakes.studio(), journal = InkJournal(studio: studio), path = InkPath(journal: journal, studio: studio, now: { [unowned self] in now })
        await journal.open(now: now)
        studio.isResting = true
        path.use(.light)
        path.fit(room)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(fakes.windows.count, 0)
        studio.isResting = false
        path.refresh()
        try await wait { path.images.count == 3 }
    }

    func testAfterAWalkOnlyWhatIsMissingIsPainted() async throws {
        let (path, _) = try await opened()
        path.mode = .honor
        path.shrink()
        XCTAssertEqual(Set(path.images.keys), [.honor])
        path.refresh()
        try await wait { path.images.count == 3 }
        XCTAssertEqual(fakes.windows.dropFirst(6).map(\.today.mode), [.wander, .wander, .seek, .seek])
    }

    /// Light words on a light painting cannot be read.
    func testWordsGoWithThePaintingThatIsSeen() async throws {
        let (path, journal) = try await opened()
        XCTAssertEqual(path.shown?.paper, .light)
        path.use(.dark)
        XCTAssertNil(path.shown, "paper, until there is a dark painting")
        XCTAssertTrue(path.images.isEmpty)
        try await wait { path.shown?.paper == .dark }
        now += 9 * 3600
        path.refresh()
        XCTAssertNotEqual(path.shown?.sunElevation, path.today?.sunElevation, "the old hour is still there")
        _ = journal
    }

    func testAWalkMoreReachesPathByItself() async throws {
        let (path, journal) = try await opened()
        fakes.walks = EmakiWalks.moon(334, count: 9) { walk, _ in walk.line = EmakiWalks.loop }
        await journal.open(now: now)
        try await wait { path.today?.landHeight == journal.land?.height }
    }

    // MARK: - When the app starts again

    /// As after another start of the app: everything is new but the shelf.
    private func started(_ paper: InkPaper = .light, _ room: InkToday.Room? = nil) -> (path: InkPath, journal: InkJournal) {
        let (path, journal) = made()
        path.use(paper)
        path.fit(room ?? self.room)
        return (path, journal)
    }

    private func leftBehind() async throws {
        let (path, _) = try await opened()
        try await wait { self.fakes.shelf.today(on: .light) != nil }
        path.rest()
    }

    func testTheLastPaintingIsThereBeforeTheWalksAreRead() async throws {
        try await leftBehind()
        let before = fakes.windows.count, (path, journal) = started()
        XCTAssertEqual(journal.state, .opening)
        XCTAssertEqual(path.images[.wander]?.count, 2)
        XCTAssertEqual(path.shown?.paper, .light)
        XCTAssertNotNil(path.walker)
        XCTAssertEqual(fakes.windows.count, before)
    }

    func testWhatIsStillTrueIsNotPaintedAgain() async throws {
        try await leftBehind()
        let before = fakes.windows.count, (path, journal) = started()
        await journal.open(now: now)
        try await wait { path.images.count == 3 }
        XCTAssertEqual(fakes.windows.dropFirst(before).map(\.today.mode), [.honor, .honor, .seek, .seek])
    }

    func testAnotherHourComesUpThroughTheLastPainting() async throws {
        try await leftBehind()
        now += 8 * 3600
        let (path, journal) = started()
        let old = try XCTUnwrap(path.shown?.sunElevation)
        await journal.open(now: now)
        try await wait { path.images.count == 3 }
        XCTAssertNotEqual(path.shown?.sunElevation, old)
        XCTAssertEqual(path.shown?.sunElevation, path.today?.sunElevation)
    }

    func testAPaintingForAnotherPaperOrScreenIsNotShown() async throws {
        try await leftBehind()
        XCTAssertNil(started(.dark).path.shown)
        XCTAssertNil(started(.light, .init(stand: 1000, foot: 1700, clock: 60)).path.shown)
    }

    /// It may show the water of the walk that is gone.
    func testAForgottenWalkIsNotThereWhenTheAppStartsAgain() async throws {
        try await leftBehind()
        fakes.shelf.forget(walksFrom: [now])
        XCTAssertNil(started().path.shown)
        XCTAssertNil(fakes.shelf.today(on: .light))
    }

    /// The theme changes back and forth while the other two choices are being painted.
    func testNothingIsLeftFromThePaperBefore() async throws {
        let (path, _) = try await opened()
        path.use(.dark)
        try await wait { self.fakes.shelf.today(on: .dark) != nil && path.images.count == 3 }
        path.use(.light)
        try await wait { path.images.count == 3 }
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.15) }
        path.use(.dark)
        try await wait { self.fakes.windows.last?.today.paper == .dark && path.images.count == 1 }
        let before = fakes.windows.count
        path.use(.light)
        try await wait { path.images.count == 3 }
        XCTAssertEqual(fakes.windows.dropFirst(before).map(\.today).filter { $0.paper == .light }.map(\.mode), [.honor, .honor, .seek, .seek])
    }

    func testTheLastPaintingDoesNotHaveToFadeIn() {
        let stage = InkPathStage(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        stage.show([EmakiSample.painting().image], isStill: false, isAtOnce: true)
        XCTAssertEqual(stage.subviews.map(\.layer.opacity), [1])
        XCTAssertNil(stage.subviews[0].layer.animation(forKey: "opacity"))
    }
}
