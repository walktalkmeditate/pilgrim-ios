import XCTest
@testable import Pilgrim

final class InkEchoTests: XCTestCase {
    /// Every second walk goes around the lake, and the others somewhere else.
    private func land(_ count: Int) -> InkLand {
        let elsewhere = EmakiLine(EmakiWalks.fixes(EmakiWalks.circle(), longitude: 5))
        let walks = EmakiWalks.moon(330, count: count) { walk, index in walk.line = index % 2 == 0 ? EmakiWalks.loop : (index == 1 ? elsewhere : nil) }
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: 330)))
    }

    func testEveryoneAnswersOnceAndTheRingsGoOn() {
        for count in [0, 1, 7, 100] {
            var echo = InkEcho(count: count), answers: [Int] = [], rings = 0
            for _ in 0..<200 {
                let (hasRing, now) = echo.pass(0.05)
                rings += hasRing ? 1 : 0
                answers += now
            }
            XCTAssertEqual(answers, Array(0..<count))
            XCTAssertEqual(rings, 10, "one a second for as long as it is held")
        }
    }

    func testTheSameWaterIsWhereTheSameWayWasWalked() throws {
        let land = land(9), places = land.places
        let others = land.others(like: places[4]), far = others.map { abs($0.up - places[4].up) }
        XCTAssertEqual(Set(others.map(\.walk.id)), Set([0, 2, 6, 8].map { places[$0].walk.id }))
        XCTAssertEqual(far, far.sorted(), "the nearest first")
        XCTAssertEqual(land.next(after: places[4])?.walk.id, places[2].walk.id)
        XCTAssertEqual(land.next(after: places[0])?.walk.id, places[8].walk.id, "after the oldest the newest again")
        XCTAssertNil(land.next(after: places[1]), "nobody walked there again")
        XCTAssertTrue(land.others(like: places[3]).isEmpty, "a walk without a route has no place")
        // What answers and what the painting deepens are the same.
        XCTAssertEqual(land.others(like: places[8]).count + 1, places[8].visits)
    }

    func testAFingerFindsTheWater() throws {
        let land = land(5), place = land.places[2]
        XCTAssertEqual(land.water(x: place.x + 20, up: place.up - 10, reach: 60)?.walk.id, place.walk.id)
        XCTAssertNil(land.water(x: 500, up: place.up, reach: 60))
        XCTAssertEqual(land.water(x: place.x, up: land.words[2].bottom + 5, reach: 60)?.walk.id, place.walk.id, "its words belong to it")
        XCTAssertNil(land.water(x: land.places[3].x, up: land.places[3].up, reach: 60), "no water there")
    }
}
