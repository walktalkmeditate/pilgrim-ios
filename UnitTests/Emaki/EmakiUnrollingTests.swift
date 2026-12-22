import XCTest
@testable import Pilgrim

@MainActor
final class EmakiUnrollingTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private let now = EmakiWalks.day(5, of: 334)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = (330...334).flatMap { EmakiWalks.moon($0, count: 2) }
    }

    override func tearDown() async throws { fakes.files.clean() }

    func testMoons_areNewestFirst() async {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        XCTAssertEqual(unrolling.state, .open)
        XCTAssertEqual(unrolling.leaves.map(\.moon), [334, 333, 332, 331, 330])
        XCTAssertEqual(fakes.painted.count, 0, "nothing is painted before it is looked at")
    }

    func testLookingAtAMoon_paintsItFirstAndOneOnEachSide() async {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        await unrolling.show(332)
        XCTAssertEqual(fakes.painted.map(\.month.id), [332, 331, 333])
        await unrolling.show(330)
        XCTAssertEqual(Set(unrolling.paintings.keys), [330, 331], "the others have left memory")
    }

    /// An import can archive walks while the scroll is open.
    func testWalkArchivedWhileLookedAt_goesFromTheScreenAndIsPaintedAgain() async throws {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        await unrolling.show(332)
        let gone = try XCTUnwrap(fakes.walks.firstIndex { LunationCalendar.lunation(containing: $0.start).index == 332 })
        fakes.walks[gone].isReleased = true
        fakes.shelf.forget(walksFrom: [fakes.walks[gone].start])
        for _ in 0..<100 where !unrolling.paintings.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(Set(unrolling.paintings.keys), [], "they may hold the route")
        await unrolling.show(332)
        XCTAssertEqual(Set(unrolling.paintings.keys), [331, 332, 333])
        XCTAssertEqual(unrolling.roll?.book.walks.filter(\.isReleased).map(\.id), [fakes.walks[gone].id])
    }

    /// Deleting the only walk of the first moon shortens the scroll under whoever looks at it.
    func testMoonThatIsGone_makesWayForTheNewest() async {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        XCTAssertEqual([332, 320, nil].map(unrolling.present), [332, 334, 334])
    }

    func testNoWalks_isAnEmptyScroll() async {
        fakes.walks = []
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        XCTAssertEqual(unrolling.state, .empty)
    }

    func testPictureToShare_isNamedAfterTheMoon() async throws {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        await unrolling.show(332)
        let none = await unrolling.picture(of: 330), url = try await XCTUnwrapAsync(await unrolling.picture(of: 332))
        XCTAssertNil(none)
        XCTAssertEqual(url.lastPathComponent, "\(EmakiWords.name(of: 332)).png")
    }

    private func XCTUnwrapAsync<T>(_ value: @autoclosure () async throws -> T?) async throws -> T {
        let value = try await value()
        return try XCTUnwrap(value)
    }
}
