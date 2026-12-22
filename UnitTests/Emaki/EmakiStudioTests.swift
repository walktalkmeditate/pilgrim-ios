import XCTest
@testable import Pilgrim

final class EmakiStudioTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private let now = EmakiWalks.day(5, of: 331)

    override func setUp() {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(330, count: 3) { $0.line = $1 == 0 ? EmakiWalks.loop : EmakiWalks.line }
            + [EmakiWalks.walk(EmakiWalks.hour(12, day: 2, of: 331))]
    }

    override func tearDown() { fakes.files.clean() }

    private func painting(_ studio: EmakiStudio, _ roll: EmakiRoll, moon: Int = 330) async throws -> EmakiPainting? {
        await studio.painting(of: try XCTUnwrap(roll.leaf(of: moon)), in: roll)
    }

    private func isCancelled(_ work: () async throws -> Void) async -> Bool {
        do { try await work() } catch { return error is CancellationError }
        return false
    }

    // MARK: - Opening

    func testOpening_decidesEveryMoonAndWritesItDown() async throws {
        let roll = try await fakes.studio().open(now: now)
        XCTAssertEqual(roll.book.leaves.map(\.moon), [330, 331])
        XCTAssertEqual(Set(fakes.shelf.ledger().entries.keys), [330], "the moon that has ended")
    }

    func testOpeningAgain_seesNewWalksAndRemembersTheOthers() async throws {
        let studio = fakes.studio()
        _ = try await studio.open(now: now)
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 331)))
        let roll = try await studio.open(now: now)
        XCTAssertEqual(roll.leaf(of: 331)?.range.count, 2)
        XCTAssertEqual(fakes.known, [0, 4])
    }

    /// The walks were read before the archiving, and still hold the route that was taken away.
    func testWalkArchivedWhileReading_isReadAgain() async throws {
        let fakes = try XCTUnwrap(fakes), gone = fakes.walks[0]
        fakes.whileReading = {
            guard fakes.readings == 1 else { return }
            fakes.walks[0] = EmakiWalk(id: gone.id, start: gone.start, end: gone.end, km: gone.km, isReleased: true)
            fakes.shelf.forget(walksFrom: [gone.start])
        }
        let roll = try await fakes.studio().open(now: now)
        XCTAssertEqual(fakes.readings, 2)
        XCTAssertEqual(roll.book.walks.filter(\.isReleased).map(\.id), [gone.id])
        XCTAssertEqual(roll.edition, fakes.shelf.edition)
        XCTAssertEqual(fakes.known, [0, 0], "nothing remembered from before")
    }

    func testPlaceOfAWalk_isItsMoonAndItsPart() async throws {
        fakes.walks[1].isReleased = true
        let roll = try await fakes.studio().open(now: now)
        let places = fakes.walks.map { roll.place(of: $0.id) }
        XCTAssertEqual(places.map { $0?.leaf.moon }, [330, 330, 330, 331])
        XCTAssertEqual(places.map { $0?.owner }, [.walk(0), .released(0), .walk(1), .walk(0)])
        XCTAssertNil(roll.place(of: UUID()))
    }

    // MARK: - Painting

    func testPaintedMoon_isNotPaintedAgain() async throws {
        var studio = fakes.studio()
        var roll = try await studio.open(now: now)
        _ = try await painting(studio, roll)
        studio = fakes.studio()
        roll = try await studio.open(now: now)
        let again = try await painting(studio, roll)
        XCTAssertNotNil(again)
        XCTAssertEqual(fakes.painted.count, 1)
    }

    func testMarkGivenLater_paintsAgain() async throws {
        let studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        fakes.walks[0].mark = .extraordinary
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(fakes.painted.map { $0.month.walks[0].mark }, [nil, .extraordinary])
        XCTAssertEqual(fakes.files.pictures.count, 1)
    }

    func testWalkArchivedWhilePainting_leavesNoPicture() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now), shelf = fakes.shelf, start = fakes.walks[0].start
        fakes.whilePainting = { shelf.forget(walksFrom: [start]) }
        let shown = try await painting(studio, roll)
        XCTAssertNil(shown, "it still holds the route")
        XCTAssertEqual(fakes.painted.count, 1)
        XCTAssertEqual(fakes.files.pictures, [])
        let late = try await painting(studio, roll)
        XCTAssertNil(late, "from a roll that still has the walk")
        XCTAssertEqual(fakes.painted.count, 1)
    }

    // MARK: - Photos

    func testPhotoMovedToICloud_keepsItsColorsAndADeletedOneLosesThem() async throws {
        fakes.walks[0].photos = ["a", "b"]
        fakes.photos = ["a": true, "b": true]
        var studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        fakes.photos = ["a": false]
        studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(fakes.painted.map { $0.month.walks[0].photos.count }, [2, 1])
        XCTAssertEqual(Set(fakes.shelf.colors().keys), ["a"], "no trace of the deleted one")
    }

    func testPhotoTakenOffAWalk_leavesNoColorsBehind() async throws {
        fakes.walks[0].photos = ["a"]
        fakes.photos = ["a": true]
        let studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(Set(fakes.shelf.colors().keys), ["a"])
        fakes.walks[0].photos = []
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(fakes.shelf.colors(), [:])
    }

    // MARK: - Resting

    func testWhileAWalkIsOn_nothingIsReadOrPainted() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        studio.isResting = true
        let refused = await isCancelled { _ = try await studio.open(now: now) }, none = try await painting(studio, roll)
        XCTAssertTrue(refused)
        XCTAssertNil(none)
        XCTAssertEqual([fakes.readings, fakes.painted.count], [1, 0])
        studio.isResting = false
        let after = try await painting(studio, roll)
        XCTAssertNotNil(after)
    }

    func testWalkBeginningWhilePainting_stopsIt() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        fakes.whilePainting = { studio.isResting = true }
        let stopped = try await painting(studio, roll)
        XCTAssertNil(stopped)
        XCTAssertEqual(fakes.files.pictures, [])
    }

    func testPainting_staysOffTheMainThread() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        fakes.whilePainting = { XCTAssertFalse(Thread.isMainThread) }
        _ = try await painting(studio, roll)
        XCTAssertEqual(fakes.painted.count, 1)
    }

    func testCoordinator_letsTheStudioRestDuringAWalk() {
        let coordinator = MainCoordinator()
        coordinator.activeWalkViewModel = ActiveWalkViewModel()
        XCTAssertTrue(EmakiStudio.shared.isResting)
        coordinator.cancelWalk()
        XCTAssertFalse(EmakiStudio.shared.isResting)
    }
}
