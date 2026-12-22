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
