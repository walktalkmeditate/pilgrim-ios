import XCTest
@testable import Pilgrim

/// A finished moon loses the shapes of walks archived later, and nothing else.
final class EmakiArchivingTests: XCTestCase {
    private func book(_ walks: [EmakiWalk], _ ledger: EmakiLedger = .init(), now moon: Int = 336) -> EmakiBook {
        EmakiBook(walks, ledger: ledger, wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon))
    }

    private func archived(_ walk: EmakiWalk) -> EmakiWalk {
        EmakiWalk(id: walk.id, start: walk.start, end: walk.end, km: walk.km, sitMinutes: walk.sitMinutes, talkMinutes: walk.talkMinutes, isReleased: true)
    }

    private func month(_ moon: Int, _ book: EmakiBook) throws -> EmakiMonth {
        book.composition(of: try XCTUnwrap(book.leaves.first { $0.moon == moon })) { _ in nil }.month
    }

    private func date(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    func testNightOfLanterns_staysDark() throws {
        let home = EmakiWalks.moon(330, count: 3)
        let trip = (10..<14).map { EmakiWalks.walk(EmakiWalks.hour(0, day: $0, of: 330, longitude: 170), longitude: 170) }
        let before = book(home + trip)
        XCTAssertEqual(before.leaves[0].scene, .lanterns)
        for after in [book(home, before.ledger), book(home + trip.map(archived), before.ledger)] {
            XCTAssertEqual(after.leaves[0].scene, .lanterns)
            XCTAssertLessThan(try month(330, after).sunElevation, EmakiAlmanac.night)
        }
    }

    func testEclipseAndSolstice_surviveArchiving() throws {
        let eclipse = EmakiWalks.walk(try date("2026-03-03T09:00:00Z")), solstice = EmakiWalks.walk(try date("2026-12-21T21:00:00Z"))
        let moons = [eclipse, solstice].map { LunationCalendar.lunation(containing: $0.start).index }
        for walks in [[eclipse, solstice], [archived(eclipse), archived(solstice)]] {
            let book = book(walks, now: moons[1])
            XCTAssertEqual(try month(moons[0], book).rule, .eclipse)
            XCTAssertTrue(try month(moons[1], book).winterSolstice)
        }
    }

    /// The goose came for a walk that is still there. Archived walks have no climb or place, so on paper others are now rarer.
    func testArchivingOldWalks_leavesLaterVisitorsAlone() throws {
        let old = EmakiWalks.moon(330, count: 12) { walk, _ in
            walk.climb = 90
            walk.temperature = 15
        }
        let long = EmakiWalks.moon(331, count: 1) { walk, _ in
            walk.km = 4
            walk.climb = 80
        }
        let before = book(old + long)
        XCTAssertEqual(before.leaves[1].visitor, .goose)
        let after = book(old.map(archived) + long, before.ledger)
        XCTAssertEqual(after.leaves[1].visitor, .goose)
        XCTAssertNil(book(old + long.map(archived), before.ledger).leaves[1].visitor, "its own walk is gone")
    }

    func testArchivingOldWalks_leavesLaterAccentsAlone() throws {
        let old = (330..<333).flatMap { moon in
            EmakiWalks.moon(moon, count: 2) { walk, _ in
                walk.mark = .extraordinary
                walk.seekArrivals = 1
            }
        }
        let rich = EmakiWalks.moon(333, count: 4) { walk, index in
            walk.mark = index == 0 ? .extraordinary : .transformative
            walk.seekArrivals = 1
            walk.honorArrival = true
            walk.talkMinutes = 35
            walk.line = EmakiWalks.loop
        }
        let before = book(old + rich), after = book(old.map(archived) + rich, before.ledger)
        XCTAssertEqual(try month(333, after).walks.map(\.mark), try month(333, before).walks.map(\.mark))
        XCTAssertEqual(try month(333, after).walks.map(\.seekArrivals), try month(333, before).walks.map(\.seekArrivals))
        XCTAssertEqual(try month(333, after).walks.map(\.honorArrival), try month(333, before).walks.map(\.honorArrival))
    }

    func testGreatTree_staysAPineWithoutThePeacefulWalk() throws {
        for moon in 330..<336 {
            let walks = EmakiWalks.moon(moon, count: 2) { walk, index in walk.mark = index == 0 ? .peaceful : nil }
            let before = book(walks), after = book([archived(walks[0]), walks[1]], before.ledger)
            XCTAssertEqual(before.leaves[0].scene, .tree)
            XCTAssertEqual(try month(moon, before).tree, .pine)
            XCTAssertEqual(try month(moon, after).tree, .pine)
        }
    }

    func testGreatTree_doesNotBecomeAPineWhenItsBlossomIsArchived() throws {
        let walks = EmakiWalks.moon(330, count: 2) { walk, index in
            walk.seekArrivals = index == 0 ? 1 : 0
            walk.mark = index == 1 ? .peaceful : nil
        }
        let before = book(walks)
        XCTAssertEqual(try month(330, before).tree, .broad)
        XCTAssertEqual(try month(330, book([archived(walks[0]), walks[1]], before.ledger)).tree, .broad)
    }

    func testSeason_staysAfterATripSouthIsArchived() throws {
        let home = EmakiWalks.moon(330, count: 1)
        let trip = (10..<12).map { EmakiWalks.walk(EmakiWalks.hour(12, day: $0, of: 330), latitude: -40) }
        let before = book(home + trip), after = book(home + trip.map(archived), before.ledger)
        XCTAssertEqual(try month(330, after).dayOfYear, try month(330, before).dayOfYear)
        XCTAssertEqual(try month(330, after).tree, try month(330, before).tree)
    }

    func testSolsticeAbroad_isStillWinterWhenArchived() throws {
        let home = EmakiWalks.moon(LunationCalendar.lunation(containing: try date("2026-06-21T12:00:00Z")).index, count: 1)
        let trip = try [0.0, 1, 2].map { EmakiWalks.walk(try date("2026-06-21T12:00:00Z").addingTimeInterval($0 * 3600), latitude: -40) }
        let moon = LunationCalendar.lunation(containing: trip[0].start).index, before = book(home + trip, now: moon + 1)
        XCTAssertTrue(try month(moon, before).winterSolstice)
        XCTAssertTrue(try month(moon, book(home + trip.map(archived), before.ledger, now: moon + 1)).winterSolstice)
    }

    /// Marks can be given to old walks, and what a walk earns must show.
    func testMarkGivenLater_shows() throws {
        for moon in 330..<336 {
            var walks = EmakiWalks.moon(moon, count: 2)
            let before = book(walks)
            walks[0].mark = .transformative
            let after = try month(moon, book(walks, before.ledger))
            XCTAssertEqual(after.walks[0].mark, .transformative)
            XCTAssertEqual(after.tree, .broad, "only this one can turn red")
        }
    }

    func testMarksGivenLater_stillLeaveThreeAccents() throws {
        var walks = EmakiWalks.moon(330, count: 4) { walk, index in
            walk.line = EmakiWalks.loop
            walk.seekArrivals = index == 0 ? 1 : 0
            walk.honorArrival = index == 1
        }
        let before = book(walks)
        (walks[2].mark, walks[3].mark) = (.transformative, .extraordinary)
        let after = book(walks, before.ledger)
        XCTAssertEqual(EmakiAccent.due(in: try month(330, after), scene: after.leaves[0].scene).count, 3)
    }

    /// With the date of a walk, an exact height of the sun would tell roughly where it was.
    func testLedger_keepsTheSunInWholeDegrees() throws {
        let entry = try XCTUnwrap(book(EmakiWalks.moon(330, count: 1)).ledger[330])
        XCTAssertEqual(entry.sun, entry.sun.rounded())
    }
}
