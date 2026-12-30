import XCTest
@testable import Pilgrim

final class InkWayTests: XCTestCase {
    private let screens = [InkToday.Room(stand: 1560, foot: 2174, clock: 154), InkToday.Room(stand: 1060, foot: 1779, clock: 53)]
    private func ways() -> [InkWay] { screens.map { InkWay(room: $0, last: 9000) } }

    func testTheWalkerNeverLeavesTheScreen() {
        for way in ways() {
            for position in stride(from: 0, through: way.journal * 3, by: 7) {
                let down = way.walker(at: position) - position
                XCTAssertGreaterThan(down - way.walkerHeight(at: position), way.room.clock, "\(position)")
                XCTAssertLessThanOrEqual(down, way.room.stand + 0.001, "\(position)")
            }
        }
    }

    /// Whoever looks at the walker must not see them jump, start or stop.
    func testTheWalkerNeverChangesSpeedAtOnce() {
        for way in ways() {
            let places = stride(from: 0, through: way.journal * 2, by: 5).map { way.walker(at: $0) }
            let steps = zip(places.dropFirst(), places).map { $0 - $1 }
            XCTAssertTrue(steps.allSatisfy { $0 >= 0 }, "never back the other way")
            for (after, before) in zip(steps.dropFirst(2), steps.dropFirst()) { XCTAssertEqual(after, before, accuracy: 0.25) }
        }
    }

    func testTheWalkerStopsWhereTheLandEnds() {
        XCTAssertEqual(InkWay(room: screens[0], last: 5000).walker(at: 8000), 5000)
    }

    /// The house lies far below the middle of the last screen.
    func testAtTheEndTheWalkerGoesOnAloneToTheHouse() {
        for (room, height) in [(screens[0], 9000.0), (screens[1], 9000), (screens[0], 2500), (screens[1], 2500)] {
            let end = room.clock + height, way = InkWay(room: room, last: room.foot + room.clock + height - 480, end: end)
            XCTAssertEqual(way.walker(at: end), way.last, accuracy: 0.5)
            let places = stride(from: way.journal, through: end, by: 5).map { way.walker(at: $0) }, steps = zip(places.dropFirst(), places).map { $0 - $1 }
            XCTAssertTrue(steps.allSatisfy { $0 >= 0 })
            XCTAssertLessThan((places.last ?? 0) - end, room.foot, "and they are on the screen")
            if height > 5000 { XCTAssertLessThan(steps.max() ?? 0, 5 * 2.2, "without running") }
        }
    }

    func testTheChoicesAreGoneAfterAQuarterOfTheWay() {
        let way = ways()[0]
        XCTAssertEqual(way.strength(at: 0), 1)
        XCTAssertEqual(way.strength(at: way.journal / 4), 0)
        XCTAssertEqual(way.strength(at: way.journal), 0)
    }

    func testLettingGoInBetweenGoesToTheNearerPlace() {
        let way = ways()[0], half = way.journal / 2
        XCTAssertEqual(way.rest(half - 10, from: half - 300), 0)
        XCTAssertEqual(way.rest(half + 10, from: half - 300), way.journal)
        XCTAssertEqual(way.rest(way.journal + 900, from: half), way.journal + 900, "a throw goes on through the Journal")
    }

    func testAThrowUpThroughTheJournalEndsAtItsTop() {
        let way = ways()[0]
        XCTAssertEqual(way.rest(-500, from: way.journal + 2000), way.journal)
        XCTAssertEqual(way.rest(way.journal + 700, from: way.journal + 2000), way.journal + 700)
    }

    func testFromFarDownThereIsNoRide() {
        let way = ways()[0]
        XCTAssertTrue(way.isRide(from: way.journal))
        XCTAssertFalse(way.isRide(from: way.journal * 4))
    }

    func testTheLandFindsThePlaceWhereTheWalkerStands() {
        let room = InkToday.Room(stand: 1200, foot: 1700, clock: 120), way = InkWay(room: room, last: 9000, end: 8000)
        for y in [2600.0, 4000, 6000] { XCTAssertEqual(way.walker(at: way.position(for: y)), y, accuracy: 0.01) }
        XCTAssertEqual(way.position(for: 0), way.journal, "not up to Path")
        XCTAssertEqual(way.position(for: 20_000), 8000, "all the way down to the house, and no further")
    }
}
