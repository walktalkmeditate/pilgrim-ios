import XCTest
@testable import Pilgrim

final class InkLandTests: XCTestCase {
    private let moon = 330

    private func land(_ walks: [EmakiWalk], now: Date? = nil) -> InkLand {
        let now = now ?? EmakiWalks.day(28, of: moon)
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: now))
    }

    private func walks(_ count: Int, of moon: Int) -> [EmakiWalk] {
        EmakiWalks.moon(moon, count: min(count, 28)) { walk, index in walk.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line }
    }

    func testWithoutWalksThereIsNoLand() {
        let land = land([])
        XCTAssertEqual(land.height, 0)
        XCTAssertEqual(land.pageCount, 0)
    }

    func testOneWalkHasAPlaceWithRoomAboveAndBelow() throws {
        let land = land(walks(1, of: moon))
        let place = try XCTUnwrap(land.places.first)
        XCTAssertEqual(land.places.count, 1)
        XCTAssertGreaterThan(place.up, 200)
        XCTAssertLessThan(place.up, land.height - 300)
    }

    func testAFullMoonGetsMoreLandAndNotSmallerWalks() {
        let few = land(walks(14, of: moon)), many = land(walks(28, of: moon))
        XCTAssertEqual(many.places.count, 28)
        XCTAssertGreaterThan(many.height, few.height + 14 * 200)
        for (older, newer) in zip(many.places, many.places.dropFirst()) { XCTAssertGreaterThanOrEqual(newer.up - older.up, 200) }
    }

    private func noon(_ day: String) throws -> Date {
        let read = ISO8601DateFormatter()
        return try XCTUnwrap(read.date(from: day + "T12:00:00Z"))
    }

    /// A walk each week of June, three of them around the solstice, and one in July.
    private func summer(latitude: Double = 40) throws -> InkLand {
        let walks = try ["2026-06-07", "2026-06-14", "2026-06-20", "2026-06-21", "2026-06-22", "2026-07-05"].enumerated().map { index, day in
            EmakiWalks.walk(try noon(day), latitude: latitude) { $0.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line }
        }
        return try land(walks, now: noon("2026-07-08"))
    }

    func testOnlyTheFirstWalkOfASolsticeHasItsSun() throws {
        let land = try summer()
        XCTAssertEqual(land.places.map(\.turning), [nil, nil, .summerSolstice, .summerSolstice, .summerSolstice, nil])
        XCTAssertEqual(land.suns.map(\.turning), [.summerSolstice])
        let walk = land.places[2], sun = try XCTUnwrap(land.suns.first)
        XCTAssertEqual(sun.x, walk.isLeft ? 1000 : 0, "across the trail from its walk")
        XCTAssertLessThan(abs(sun.up - walk.up), 120)
    }

    /// Somebody may walk on that day alone, year after year.
    func testTheSameDayOfAnotherYearHasItsOwnSun() throws {
        let walks = try ["2025-12-21", "2026-12-21"].map { EmakiWalks.walk(try noon($0)) { $0.line = EmakiWalks.loop } }
        XCTAssertEqual(try land(walks, now: noon("2026-12-30")).suns.map(\.turning), [.winterSolstice, .winterSolstice])
    }

    func testInTheSouthJuneIsWinter() throws {
        XCTAssertEqual(try summer(latitude: -40).suns.map(\.turning), [.winterSolstice])
    }

    /// Pages are kept by what is on them, and nobody should have to wait for all of them again.
    func testAPageWithoutATurningDoesNotKnowOfAny() throws {
        let land = try summer(), sun = try XCTUnwrap(land.suns.first)
        for number in 0..<land.pageCount {
            let page = land.page(number, on: .light), text = String(decoding: try JSONEncoder().encode(page), as: UTF8.self)
            XCTAssertEqual(text.contains("suns"), page.suns != nil)
            if page.bottom < sun.up, page.top > sun.up { XCTAssertEqual(page.suns?.count, 1) }
        }
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(self.land(walks(3, of: moon)).page(0, on: .light)), as: UTF8.self).contains("suns"))
    }

    func testTheSignOfASolsticeStandsClearOfWordsAndWater() throws {
        for stretch in [1, 1.8] {
            for first in 0..<2 {
                let days = ["2026-05-30", "2026-06-07", "2026-06-14", "2026-06-21", "2026-06-29", "2026-07-05"].dropFirst(first)
                let walks = try days.map { day in EmakiWalks.walk(try noon(day)) { ($0.line, $0.km, $0.intention) = (EmakiWalks.loop, 14, "a long walk to the sea and back") } }
                let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: try noon("2026-07-08"))
                let land = InkLand(book, stretch: stretch), sign = try XCTUnwrap(land.suns.first).sign
                for words in land.words where words.left < sign.right && words.right > sign.left {
                    XCTAssertFalse(words.bottom < sign.top && words.top > sign.bottom, "stretch \(stretch)")
                }
                for place in land.places where place.x - place.width / 2 < sign.right && place.x + place.width / 2 > sign.left {
                    XCTAssertFalse(place.up - place.half < sign.top && place.up + place.half > sign.bottom, "stretch \(stretch)")
                }
            }
        }
    }

    func testOlderWalksLieLower() {
        let land = land(walks(3, of: moon - 1) + walks(3, of: moon))
        XCTAssertEqual(land.places.map(\.up), land.places.map(\.up).sorted())
        XCTAssertEqual(land.places.map(\.walk.start), land.places.map(\.walk.start).sorted())
    }

    func testLargerWordsGetMoreLand() {
        let book = EmakiBook(walks(5, of: moon), ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon))
        let usual = InkLand(book), large = InkLand(book, stretch: 1.8)
        XCTAssertGreaterThan(large.places[3].up - large.places[2].up, 400)
        XCTAssertEqual(usual.places.map(\.x), large.places.map(\.x))
    }

    /// Under a single walk there would otherwise be nothing but bare screen.
    func testAShortLandStillFillsTheScreen() {
        let land = land(walks(1, of: moon))
        XCTAssertGreaterThanOrEqual(land.height, 2400)
        XCTAssertGreaterThan(land.places[0].up, land.height - 600, "the walk is near the top, where the Journal opens")
    }

    func testThereIsLandBehindTheClockAndTheBar() {
        for count in 1...12 {
            let land = land(walks(count, of: moon))
            XCTAssertGreaterThanOrEqual(Double(land.pageCount) * InkPage.height, land.height + 500)
        }
    }

    /// The land runs on behind the bar, and the words of the first walk must not.
    func testTheFirstWalkStandsClearOfTheBar() {
        for stretch in [1, 1.8] {
            let long = InkLand(
                EmakiBook(walks(20, of: moon), ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon)), stretch: stretch)
            XCTAssertGreaterThan(long.words.map(\.bottom).min() ?? 0, 240)
        }
    }

    func testTheTrailBeginsAtAHouse() throws {
        XCTAssertNil(land([]).door)
        for (count, stretch) in [(1, 1.0), (20, 1), (20, 1.8)] {
            let land = InkLand(
                EmakiBook(walks(count, of: moon), ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon)), stretch: stretch)
            let door = try XCTUnwrap(land.door), first = try XCTUnwrap(land.places.first)
            XCTAssertLessThan(door.up + 170, (land.words.first?.bottom ?? 0) - 20, "the first walk and its words stand above the roof")
            XCTAssertGreaterThan(abs(door.x - land.trail(at: door.up)), 120, "the trail goes by, and not through it")
            XCTAssertTrue((140...860).contains(door.x))
            XCTAssertGreaterThan(first.up, door.up)
            XCTAssertEqual(land.page(0, on: .light).trailFrom, door.bend)
            XCTAssertNotNil(land.page(0, on: .light).door)
            XCTAssertNil(land.page(1, on: .light).door)
        }
    }

    /// Paper that ages with every moon would be painted again with every moon.
    func testANewMoonAgesOnlyThePagesAtTheBorders() {
        let years = (0..<30).flatMap { EmakiWalks.moon(moon - 29 + $0, count: 2) { walk, _ in walk.line = EmakiWalks.loop } }
        let before = land(years), after = land(years + walks(2, of: moon + 1), now: EmakiWalks.day(28, of: moon + 1))
        let ages = stride(from: before.height, through: 0, by: -50).map { before.page(min(before.pageCount - 1, Int($0 / InkPage.height)), on: .light).age(at: $0) }
        XCTAssertEqual(ages.first ?? 1, 0, accuracy: 0.01)
        XCTAssertEqual(ages.last ?? 0, 2, accuracy: 0.01)
        XCTAssertEqual(ages, ages.sorted())
        let same = (0..<before.pageCount - 2).filter { before.page($0, on: .light) == after.page($0, on: .light) }
        XCTAssertGreaterThan(same.count, before.pageCount * 2 / 3)
    }

    func testPagesAgreeAboutTheAgeWhereTheyMeet() {
        let land = land((0..<80).flatMap { EmakiWalks.moon(moon - 79 + $0, count: 1) })
        for number in 1..<land.pageCount {
            let edge = Double(number) * InkPage.height
            // The ragged border reaches 150 beyond its page.
            for up in stride(from: edge - 200, through: edge + 200, by: 50) {
                XCTAssertEqual(land.page(number, on: .light).age(at: up), land.page(number - 1, on: .light).age(at: up), accuracy: 0.001)
            }
        }
        XCTAssertEqual(land.page(0, on: .light).age(at: 100), 5, accuracy: 0.001, "and no older than that")
    }

    /// Emaki decides it once, when the moon ends.
    func testARareMoonKeepsItsRuleHere() throws {
        let rare = try XCTUnwrap((280..<moon).first { EmakiAlmanac.isBlueMoon(LunationCalendar.lunation(at: $0), longitude: 0) })
        let land = land(walks(3, of: rare - 1) + walks(3, of: rare) + walks(3, of: rare + 1), now: EmakiWalks.day(28, of: rare + 1))
        let blue = try XCTUnwrap(land.moons.first { $0.index == rare })
        XCTAssertEqual(blue.rule, .blueMoon)
        XCTAssertNil(land.moons.last?.rule)
        let rares = (0..<land.pageCount).flatMap { land.page($0, on: .light).rares }
        XCTAssertFalse(rares.isEmpty)
        for rare in rares { XCTAssertEqual(rare, InkPage.Rare(rule: .blueMoon, foot: blue.foot, top: blue.top)) }
    }

    func testLargerWordsHaveRoomUnderAMoonToo() {
        let book = EmakiBook(
            walks(2, of: moon - 1) + walks(2, of: moon), ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon))
        func room(_ land: InkLand) -> Double { land.moons[0].top - land.places[1].up }
        XCTAssertGreaterThan(room(InkLand(book, stretch: 1.8)), room(InkLand(book)) + 400)
    }

    func testAMoonWithoutWalksStillHangs() {
        let land = land(walks(2, of: moon - 2) + walks(2, of: moon))
        XCTAssertEqual(land.moons.map(\.index), [moon - 2, moon - 1, moon])
        XCTAssertGreaterThan(land.moons[1].top - land.moons[1].foot, 500)
        XCTAssertTrue(land.moons[1].hasSky)
    }

    func testTheNewestMoonHasNoSkyOfItsOwn() {
        let land = land(walks(2, of: moon - 1) + walks(2, of: moon))
        XCTAssertEqual(land.moons.map(\.hasSky), [true, false])
    }

    func testANewWalkIsAddedOnTopAndNothingOlderMoves() {
        let before = walks(3, of: moon - 1) + walks(3, of: moon)
        let new = EmakiWalks.walk(EmakiWalks.day(20, of: moon)) { $0.line = EmakiWalks.loop }
        let old = land(before), now = land(before + [new])
        XCTAssertEqual(Array(now.places.prefix(6)), old.places)
        XCTAssertGreaterThan(now.height, old.height)
        // A page well below the newest walk is painted from the same values, so it is not painted again.
        XCTAssertEqual(now.page(0, on: .light), old.page(0, on: .light))
    }

    func testAReleasedWalkHasNoWater() {
        var walks = walks(4, of: moon)
        walks[1].isReleased = true
        walks[1].line = nil
        let land = land(walks)
        XCTAssertEqual(land.places.map(\.hasWater), [true, false, true, true])
        let waters = Set((0..<land.pageCount).flatMap { land.page($0, on: .light).waters.map(\.up) })
        XCTAssertEqual(waters.count, 3)
        XCTAssertFalse(waters.contains(land.places[1].up))
    }

    func testTheTrailNeverBreaks() {
        let land = land(walks(4, of: moon - 3) + walks(1, of: moon - 1) + walks(5, of: moon))
        for up in stride(from: 0.0, to: land.height, by: 1) {
            XCTAssertLessThan(abs(land.trail(at: up + 1) - land.trail(at: up)), 4, "at \(up)")
        }
    }

    /// Both pages know the same trail, or it would jump at the edge between them.
    func testPagesAgreeAboutTheTrailWhereTheyMeet() {
        let land = land(walks(6, of: moon - 2) + walks(3, of: moon - 1) + walks(5, of: moon))
        for number in 1..<land.pageCount {
            let edge = Double(number) * InkPage.height, lower = land.page(number - 1, on: .light), upper = land.page(number, on: .light)
            for up in stride(from: edge - 100, through: edge + 100, by: 10) {
                XCTAssertEqual(lower.trail(at: up), land.trail(at: up), accuracy: 1e-9)
                XCTAssertEqual(upper.trail(at: up), land.trail(at: up), accuracy: 1e-9)
            }
        }
    }

    func testWaterThatCrossesAnEdgeIsOnBothPages() {
        let land = land(walks(20, of: moon))
        for number in 1..<land.pageCount {
            let edge = Double(number) * InkPage.height
            for place in land.places where place.hasWater && abs(place.up - edge) < 100 {
                XCTAssertTrue(land.page(number - 1, on: .light).waters.contains { $0.up == place.up })
                XCTAssertTrue(land.page(number, on: .light).waters.contains { $0.up == place.up })
            }
        }
    }

    func testThePagesReachTheTopOfTheLand() {
        let land = land(walks(9, of: moon))
        XCTAssertGreaterThanOrEqual(Double(land.pageCount) * InkPage.height, land.height + InkLand.headroom)
        XCTAssertLessThan(Double(land.pageCount - 1) * InkPage.height, land.height + InkLand.headroom)
    }

    /// Somebody who sits down at a walk must not hide its date.
    func testTheWordsAreClearOfTheWalkerAndOnThePage() {
        for count in 1...29 {
            let land = land(EmakiWalks.moon(330 + count % 7, count: count) { walk, _ in walk.line = nil })
            for place in land.places {
                let middle = land.wordsMiddle(of: place)
                XCTAssertTrue(middle - 150 >= 12 && middle + 150 <= 988, "\(count): \(middle)")
                XCTAssertGreaterThanOrEqual(abs(middle - land.trail(at: place.up)) - 150, 42, "the hat reaches 40 to each side")
            }
        }
    }

    /// The branch keeps clear of them.
    func testEveryWalkAndEveryMoonHasItsWords() {
        let land = land(walks(3, of: moon - 2) + walks(2, of: moon))
        XCTAssertEqual(land.words.count, land.places.count + land.moons.count + 1, "and the house has its own")
        for moon in land.moons where moon.hasSky && !moon.isMoonLeft {
            XCTAssertTrue(land.words.contains { $0.top == moon.title && $0.right > InkBranch.reach })
        }
    }

    /// A ridge through a date makes it hard to read.
    func testNoRidgeRunsThroughTheWords() {
        for stretch in [1, 1.8] {
            for count in [1, 6, 15, 28] {
                let walks = EmakiWalks.moon(moon - 1, count: count) { walk, index in walk.line = index % 3 == 0 ? EmakiWalks.loop : nil }
                let book = EmakiBook(
                    walks + self.walks(9, of: moon), ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon))
                let land = InkLand(book, stretch: stretch), hills = (0..<land.pageCount).flatMap { land.page($0, on: .light).hills }
                XCTAssertGreaterThan(hills.count, count / 2)
                // A moon's name stands in its own sky, with mountains around it.
                let inSky = land.moons.filter(\.hasSky).map(\.title)
                for words in land.words where !inSky.contains(words.top) {
                    for hill in hills {
                        guard let crest = hill.crest(over: words.left...words.right) else { continue }
                        XCTAssertFalse(crest.overlaps(words.bottom...words.top), "\(count) walks, words at \(words.top), hill at \(hill.base)")
                    }
                }
            }
        }
    }

    /// Trees, gates and lanterns stand across the trail from their water, on free land.
    func testNothingStandsOnWordsOrWater() {
        for stretch in [1, 1.8] {
            for count in [1, 6, 28] {
                let walks = EmakiWalks.moon(moon, count: count) { walk, index in
                    walk.line = index % 3 == 1 ? nil : (index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line)
                    (walk.km, walk.mark) = (12, .peaceful)
                    walk.intention = index % 2 == 0 ? "Slowly, before the year ends and the snow comes" : nil
                }
                let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(29, of: moon))
                let land = InkLand(book, stretch: stretch)
                let marks = Set((0..<land.pageCount).flatMap { land.page($0, on: .light).marks.map(\.base) })
                XCTAssertEqual(marks.count, count, "every walk has its own, with \(count) walks at \(stretch)")
                for number in 0..<land.pageCount {
                    let page = land.page(number, on: .light)
                    for mark in page.marks {
                        XCTAssertGreaterThanOrEqual(mark.height, 60)
                        let top = mark.base + mark.height, left = mark.x - 90, right = mark.x + 90
                        for words in land.words where words.right > left && words.left < right {
                            XCTAssertFalse(words.bottom < top && words.top > mark.base, "\(count) walks at \(stretch): words at \(words.top)")
                        }
                        for water in page.waters where water.x + water.width / 2 > left && water.x - water.width / 2 < right {
                            XCTAssertFalse(water.up - 60 < top && water.up + 60 > mark.base, "water at \(water.up)")
                        }
                    }
                }
            }
        }
    }

    func testAnIntentionNeedsRoomAndIsLeftOutInTheLargestText() {
        let walks = EmakiWalks.moon(moon, count: 1) { walk, _ in
            (walk.line, walk.intention) = (EmakiWalks.loop, "Slowly, before the year ends")
        }
        let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon))
        XCTAssertEqual(InkLand(book).places[0].intention, "Slowly, before the year ends")
        XCTAssertGreaterThan(InkLand(book).words[0].top - InkLand(book).words[0].bottom, 100)
        XCTAssertNil(InkLand(book, stretch: 1.3).places[0].intention)
    }

    func testEachWalkIsFoundByItsHeight() {
        let land = land(walks(9, of: moon - 1) + walks(4, of: moon))
        for (index, place) in land.places.enumerated() {
            XCTAssertEqual(land.place(at: place.up + 30, within: 40), index)
            XCTAssertNil(land.place(at: place.up + 90, within: 40))
        }
        XCTAssertNil(land.place(at: land.height + 500, within: 40))
    }
}
