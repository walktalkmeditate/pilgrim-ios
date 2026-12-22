import XCTest
@testable import Pilgrim

final class EmakiVisitorChoiceTests: XCTestCase {
    /// Twelve plain walks in one moon, then one in the next.
    private func visitor(history: Int = 12, _ change: @escaping (inout EmakiWalk) -> Void) -> EmakiVisitor? {
        let earlier = EmakiWalks.moon(329, count: history) { walk, _ in
            walk.sitMinutes = 10
            walk.talkMinutes = 10
            walk.climb = 50
            walk.windSpeed = 6
            walk.temperature = 15
        }
        let walks = earlier + [EmakiWalks.walk(EmakiWalks.hour(12, day: 2, of: 330), change)]
        return choose(walks, from: history)
    }

    private func choose(_ walks: [EmakiWalk], from first: Int) -> EmakiVisitor? {
        let skies = EmakiAlmanac.placed(walks)
        return EmakiVisitorChoice.visitors(walks, skies: skies, suns: EmakiAlmanac.sunHeights(skies), from: first).first?.visitor
    }

    private func at(_ hour: Double) -> (inout EmakiWalk) -> Void {
        { walk in
            walk.start = EmakiWalks.hour(hour, day: 2, of: 330)
            walk.end = walk.start.addingTimeInterval(1800)
        }
    }

    func testEachVisitor_comesForItsOwnWalk() {
        XCTAssertEqual(visitor(at(23)), .owl)
        XCTAssertEqual(visitor(at(1)), .owl)
        XCTAssertEqual(visitor(at(5)), .hare)
        XCTAssertEqual(visitor { $0.sitMinutes = 40 }, .crane)
        XCTAssertEqual(visitor { $0.km = 12 }, .goose)
        XCTAssertEqual(visitor { $0.climb = 400 }, .goat)
        XCTAssertEqual(visitor { $0.talkMinutes = 45 }, .crow)
        XCTAssertEqual(visitor { $0.condition = .lightRain }, .frog)
        XCTAssertEqual(visitor { $0.condition = .snow }, .fox)
        XCTAssertEqual(visitor { $0.windSpeed = 14 }, .kite)
        XCTAssertEqual(visitor { $0.temperature = 36 }, .dragonfly)
        XCTAssertEqual(visitor { $0.temperature = -8 }, .deer)
        XCTAssertEqual(visitor { $0.latitude = 48 }, .turtle)
    }

    func testOrdinaryWalk_bringsNobody() {
        XCTAssertNil(visitor { $0.sitMinutes = 10 })
    }

    func testFirstTenWalks_bringNobody() {
        XCTAssertNil(visitor(history: 9) { $0.km = 12 })
        XCTAssertEqual(visitor(history: 10) { $0.km = 12 }, .goose)
    }

    func testReleasedWalk_bringsNobody() {
        XCTAssertNil(visitor { walk in
            walk.km = 12
            walk.isReleased = true
        })
    }

    /// Late walks that were archived have no place of their own, and were late all the same.
    func testNightsThatWereArchived_stillCount() {
        let home = EmakiWalks.moon(328, count: 1), late = EmakiWalks.moon(329, count: 12) { walk, index in
            walk.start = EmakiWalks.hour(26, day: 1 + index, of: 329)
            walk.end = walk.start.addingTimeInterval(1800)
            (walk.isReleased, walk.latitude, walk.longitude) = (true, nil, nil)
        }
        let evening = EmakiWalks.walk(EmakiWalks.hour(23, day: 2, of: 330))
        XCTAssertNil(choose(home + late + [evening], from: 13))
    }

    func testTheMostUnusual_wins() {
        XCTAssertEqual(visitor { walk in
            walk.km = 4
            walk.talkMinutes = 60
        }, .crow)
    }
}
