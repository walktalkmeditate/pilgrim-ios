import XCTest
@testable import Pilgrim

final class InkTodayTests: XCTestCase {
    private let moon = 334
    private let room = InkToday.Room(stand: 1560, foot: 2174, clock: 154)

    private func today(
        _ walks: [EmakiWalk], paper: InkPaper = .light, mode: WalkMode = .wander, now: Date? = nil
    ) -> (today: InkToday, land: InkLand) {
        let now = now ?? EmakiWalks.day(20, of: moon)
        let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: now), land = InkLand(book)
        return (InkToday(of: EmakiRoll(book: book, edition: 0), on: land, paper: paper, mode: mode, room: room, now: now), land)
    }

    func testWithoutWalksItIsThisHourOverBareLand() {
        let now = EmakiWalks.day(20, of: moon)
        let today = InkToday(of: nil, on: nil, paper: .light, mode: .wander, room: room, now: now)
        XCTAssertNil(today.water)
        XCTAssertEqual(today.marks, [])
        XCTAssertEqual(today.landHeight, 0)
    }

    func testItsWaterIsTheLongestWalkOfThisMoon() {
        let walks = EmakiWalks.moon(moon - 1, count: 2) { walk, _ in (walk.line, walk.km) = (EmakiWalks.loop, 40) }
            + EmakiWalks.moon(moon, count: 4) { walk, index in
                (walk.line, walk.km) = (EmakiWalks.loop, [3, 9, 5, 20][index])
                walk.isReleased = index == 3
            }
        XCTAssertEqual(today(walks).today.water?.km, 9)
        XCTAssertNil(today(Array(walks.prefix(2))).today.water, "a new moon has none yet")
    }

    func testTheLastTwoThingsLeftStandBesideTheTrailNewestFirst() {
        let walks = EmakiWalks.moon(moon, count: 6) { walk, index in walk.mark = [nil, .peaceful, .extraordinary, nil, .transformative, nil][index] }
        XCTAssertEqual(today(walks).today.marks.map(\.trace.kind), [.redTree, .goldenTree])
    }

    /// Or it would be painted again with every look.
    func testAFewMinutesChangeNothing() {
        let walks = EmakiWalks.moon(moon, count: 3), noon = EmakiWalks.hour(12, day: 20, of: moon)
        XCTAssertEqual(today(walks, now: noon).today, today(walks, now: noon.addingTimeInterval(120)).today)
        XCTAssertNotEqual(today(walks, now: noon).today, today(walks, now: noon.addingTimeInterval(9 * 3600)).today)
    }

    func testTheWeatherOfTheLastWalkStaysForADay() {
        func weather(_ condition: WeatherCondition?, after hours: Double) -> InkToday.Weather? {
            let walks = EmakiWalks.moon(moon, count: 3) { walk, index in walk.condition = index == 2 ? condition : .snow }
            return today(walks, now: walks[2].end.addingTimeInterval(hours * 3600)).today.weather
        }
        XCTAssertEqual(weather(.heavyRain, after: 1), .rain)
        XCTAssertEqual(weather(.snow, after: 23), .snow)
        XCTAssertEqual(weather(.haze, after: 5), .mist)
        XCTAssertNil(weather(.lightRain, after: 25))
        XCTAssertNil(weather(.clear, after: 1), "and not that of the walk before")
        XCTAssertNil(weather(nil, after: 1))
    }

    func testAWalkOnThisDayInAnotherYearIsRemembered() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
        }
        func walk(_ start: Date, km: Double = 3, _ intention: String? = nil, isReleased: Bool = false) -> EmakiWalk {
            EmakiWalk(id: UUID(), start: start, end: start.addingTimeInterval(3600), km: km, isReleased: isReleased, intention: intention)
        }
        func remembered(_ walks: [EmakiWalk], _ now: Date) -> InkRemembered? { InkRemembered(walks, on: now, calendar: calendar) }
        let now = day(2028, 5, 4, 23)
        let old = walk(day(2025, 5, 4)), long = walk(day(2027, 5, 4), km: 20), short = walk(day(2027, 5, 4, 18), km: 2, "For my grandmother")
        XCTAssertEqual(remembered([old, long, short], now)?.walk, short.id, "the latest year, and there the one with words")
        XCTAssertEqual(remembered([old, long], now)?.walk, long.id)
        XCTAssertEqual(remembered([old], now)?.words, "3 years ago today")
        XCTAssertEqual(remembered([long], now)?.words, "A year ago today")
        XCTAssertNil(remembered([walk(day(2027, 5, 4), isReleased: true)], now))
        XCTAssertNil(remembered([walk(day(2028, 5, 4)), walk(day(2027, 5, 5)), walk(day(2027, 4, 4))], now))
        let leap = walk(day(2024, 2, 29))
        XCTAssertEqual(remembered([leap], day(2027, 2, 28))?.years, 3)
        XCTAssertNil(remembered([leap], day(2028, 2, 28)), "in a leap year it has a day of its own")
        XCTAssertEqual(remembered([leap], day(2028, 2, 29))?.years, 4)
    }

    func testTheMoonIsLitFromTheOtherSideInTheSouth() {
        func lit(_ latitude: Double) -> InkToday.Moon {
            today(EmakiWalks.moon(moon, count: 3) { walk, _ in walk.latitude = latitude }, now: EmakiWalks.day(5, of: moon)).today.moon
        }
        XCTAssertTrue(lit(40).isRightSide, "it grows from the right")
        XCTAssertFalse(lit(-40).isRightSide)
    }

    func testTheTrailGoesOverIntoTheLandsOwn() {
        for mode in WalkMode.allCases {
            let (today, land) = today(EmakiWalks.moon(moon - 1, count: 3) + EmakiWalks.moon(moon, count: 5), mode: mode)
            for y in stride(from: room.foot, through: today.end, by: 10) {
                XCTAssertEqual(today.trail(at: y), land.trail(at: today.up(at: y)), accuracy: 0.01)
            }
            let places = stride(from: room.stand, through: today.end, by: 4).map { today.trail(at: $0) }
            for (one, other) in zip(places, places.dropFirst()) { XCTAssertEqual(one, other, accuracy: 6, "it never jumps") }
        }
    }

    /// Whoever walked in Spain last month and opens the app at noon at home must not find it night.
    func testAWalkInAnotherPartOfTheWorldDoesNotTellTheHour() throws {
        let noon = EmakiWalks.hour(12, day: 20, of: moon, longitude: -100), home = try XCTUnwrap(TimeZone(secondsFromGMT: -6 * 3600))
        func sun(_ longitude: Double) -> Double {
            var walk = EmakiWalks.moon(moon, count: 1)[0]
            (walk.latitude, walk.longitude) = (40, longitude)
            return InkToday.sun(at: noon, walk, zone: home)
        }
        XCTAssertGreaterThan(sun(-100), 20)
        XCTAssertGreaterThan(sun(140), 20)
        XCTAssertGreaterThan(sun(5), 20)
    }

    // MARK: - Painted

    private func pixels(_ image: CGImage, rows: Range<Int>) throws -> [[Double]] {
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        return rows.map { row in (0..<1000).map { Double(data[row * image.bytesPerRow + $0 * 4]) } }
    }

    private func difference(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(a.count) }

    func testNoLineShowsWhereTwoWindowsMeet() throws {
        for paper in InkPaper.allCases {
            let today = today(EmakiWalks.moon(moon, count: 5) { walk, _ in walk.line = EmakiWalks.loop }, paper: paper, mode: .seek).today
            let above = try pixels(XCTUnwrap(InkPainter.paint(today, window: 0)), rows: 1490..<1500), below = try pixels(XCTUnwrap(InkPainter.paint(today, window: 1)), rows: 0..<10)
            let usual = zip(above, above.dropFirst()).map(difference).max() ?? 0
            XCTAssertLessThan(difference(above[9], below[0]), usual * 1.25 + 0.3, "\(paper)")
        }
    }

    func testItEndsInTheLand() throws {
        let today = today(EmakiWalks.moon(moon, count: 5)).today
        XCTAssertEqual(today.windowCount, 2)
        let image = try XCTUnwrap(InkPainter.paint(today, window: 1)), data = try XCTUnwrap(image.dataProvider?.data) as Data
        func alpha(_ y: Double) -> UInt8 { data[Int(y - 1500) * image.bytesPerRow + 500 * 4 + 3] }
        XCTAssertEqual(alpha(room.foot - 5), 255, "nothing of the land shows on Path")
        XCTAssertLessThan(alpha(today.end + 5), 3)
    }

    func testTheWalkerHasEveryStepAndNothingBehind() throws {
        let frames = try XCTUnwrap(InkWalker.paint(on: .light, isNight: false))
        XCTAssertEqual(frames.count, 12)
        for frame in frames { XCTAssertEqual(CGSize(width: frame.width, height: frame.height), InkWalker.frame) }
    }
}
