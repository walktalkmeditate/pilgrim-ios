import XCTest
@testable import Pilgrim

final class EmakiBookTests: XCTestCase {
    private func book(_ walks: [EmakiWalk], ledger: EmakiLedger = .init(), zodiac: ZodiacSystem? = nil, now moon: Int) -> EmakiBook {
        EmakiBook(walks, ledger: ledger, wishes: EmakiWishes(zodiac: zodiac), now: EmakiWalks.day(28, of: moon))
    }

    private func compositions(_ book: EmakiBook, before moon: Int = .max) -> [EmakiComposition] {
        book.leaves.filter { $0.moon < moon }.map { book.composition(of: $0) { _ in [[214, 78, 62]] } }
    }

    /// A year of varied walks, moons 320 to 331.
    private var year: [EmakiWalk] {
        (320..<332).flatMap { moon in
            EmakiWalks.moon(moon, count: 1 + moon * 7 % 9) { walk, index in
                walk.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line
                walk.km = Double(3 + (index + moon) % 5)
                walk.talkMinutes = Double((index * moon) % 50)
                walk.climb = Double((index * 31 + moon * 17) % 160)
                walk.photos = index % 3 == 0 ? ["photo"] : []
                walk.temperature = Double(moon % 12 * 3)
                walk.mark = index == 1 ? .extraordinary : nil
            }
        }
    }

    // MARK: - Every moon since the first walk

    func testEveryMoonSinceTheFirstWalk_hasALeaf() {
        let walks = EmakiWalks.moon(320, count: 3) + EmakiWalks.moon(323, count: 2), book = book(walks, now: 325)
        XCTAssertEqual(book.leaves.map(\.moon), Array(320...325))
        XCTAssertEqual(book.leaves.map(\.range.count), [3, 0, 0, 2, 0, 0])
        XCTAssertEqual(book.leaves.map(\.isFinished), [true, true, true, true, true, false])
        XCTAssertEqual(compositions(book).map { $0.month.rule == .noWalks }, [false, true, true, false, true, true])
    }

    func testNoWalks_isAnEmptyBook() {
        XCTAssertTrue(book([], now: 330).leaves.isEmpty)
    }

    func testFinishedMoons_areWrittenIntoTheLedgerAtOnce() {
        XCTAssertEqual(book(year, now: 331).ledger.entries.keys.sorted(), Array(320...330))
    }

    func testWalkOverTheNewMoon_belongsToTheMoonItBeganIn() {
        let walk = EmakiWalks.walk(LunationCalendar.lunation(at: 330).end.addingTimeInterval(-600))
        XCTAssertEqual(book([walk], now: 331).leaves.map(\.range.count), [1, 0])
    }

    func testNeighboringMoons_neverShareAScene() {
        let scenes = book(year, now: 331).leaves.map(\.scene)
        for (a, b) in zip(scenes, scenes.dropFirst()) where a != .tree { XCTAssertNotEqual(a, b) }
        XCTAssertGreaterThan(Set(scenes).count, 3)
    }

    // MARK: - What later changes may do

    func testLaterWalks_neverChangeAFinishedMoon() {
        let early = year.filter { $0.start < EmakiWalks.day(0, of: 327) }
        let before = compositions(book(early, zodiac: .tropical, now: 327), before: 327)
        XCTAssertEqual(before, compositions(book(year, zodiac: .tropical, now: 331), before: 327))
    }

    func testPhoneInAnotherTimeZone_paintsTheSameMoons() throws {
        let home = NSTimeZone.default, walks = year
        defer { NSTimeZone.default = home }
        let painted = try ["Pacific/Honolulu", "Pacific/Auckland"].map { name in
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: name))
            return compositions(book(walks, zodiac: .tropical, now: 331))
        }
        XCTAssertEqual(painted[0], painted[1])
    }

    func testArchivedWalk_leavesNoShapeAndTheSameScene() throws {
        let walks = year, before = book(walks, now: 332)
        let archived = walks.map { EmakiWalk(id: $0.id, start: $0.start, end: $0.end, km: $0.km, talkMinutes: $0.talkMinutes, isReleased: true) }
        let after = book(archived, ledger: before.ledger, now: 332)
        XCTAssertEqual(after.leaves.dropLast().map(\.scene), before.leaves.dropLast().map(\.scene))
        for composition in compositions(after) {
            XCTAssertTrue(composition.month.walks.isEmpty)
            XCTAssertNil(composition.month.visitor)
            XCTAssertEqual(composition.month.visits, 0)
        }
    }

    /// Archiving adds a hill. The great tree must not turn from a pine into a willow for it.
    func testArchivingAWalk_leavesTheSameKindOfTree() throws {
        for moon in 320..<332 {
            let walks = EmakiWalks.moon(moon, count: 3), before = book(walks, now: moon + 1)
            let archived = [EmakiWalk(id: walks[0].id, start: walks[0].start, end: walks[0].end, km: 3, isReleased: true)] + walks.dropFirst()
            let after = book(archived, ledger: before.ledger, now: moon + 1)
            XCTAssertEqual(before.leaves[0].scene, .tree)
            let tree = try XCTUnwrap(compositions(before)[0].month.tree, "left to the brush")
            XCTAssertEqual(compositions(after)[0].month.tree, tree)
        }
    }

    func testGreatTree_isNotAlwaysTheSame() {
        let trees = (320..<345).map { moon in compositions(book(EmakiWalks.moon(moon, count: 2), now: moon))[0].month.tree }
        XCTAssertEqual(Set(trees).count, 5)
    }

    func testSeekArrival_blossomsOnTheGreatTree() {
        let walks = EmakiWalks.moon(330, count: 1) { walk, _ in walk.seekArrivals = 1 }
        XCTAssertEqual(compositions(book(walks, now: 330))[0].month.tree, .broad)
    }

    func testArchivingAnEarlierWalk_bringsNoNewVisitor() {
        // The longest sit of all comes first, so moon 321 has no visitor.
        let walks = EmakiWalks.moon(320, count: 12) { walk, index in walk.sitMinutes = index == 0 ? 90 : 5 }
            + EmakiWalks.moon(321, count: 1) { walk, _ in walk.sitMinutes = 40 }
        let before = book(walks, now: 322)
        XCTAssertNil(before.leaves[1].visitor)
        XCTAssertEqual(book(Array(walks.dropFirst()), ledger: before.ledger, now: 322).leaves[1].visitor, nil)
    }

    func testImportedWalks_decideTheirMoonAgain() {
        let few = EmakiWalks.moon(320, count: 1), before = book(few, now: 321)
        XCTAssertEqual(before.leaves[0].scene, .tree)
        let more = few + EmakiWalks.moon(320, count: 6) { walk, _ in walk.talkMinutes = 40 }
        let after = book(more, ledger: before.ledger, now: 321)
        XCTAssertEqual(after.leaves[0].scene, .flock)
        XCTAssertEqual(after.ledger[320]?.walks.count, 7)
    }

    // MARK: - What a painting is told

    func testReturningLake_countsVisitsUpToThatMoon() {
        let walks = (320..<323).flatMap { EmakiWalks.moon($0, count: 3) { walk, index in walk.line = index < 2 ? EmakiWalks.loop : EmakiWalks.line } }
        let months = compositions(book(walks, now: 322)).map(\.month)
        XCTAssertEqual(months.map(\.visits), [2, 4, 6])
        XCTAssertEqual(months.map(\.returningWalk), [1, 1, 1])
        XCTAssertEqual(months[0].walks[0].place, months[0].walks[1].place)
    }

    func testZodiac_onlyWhenWished() {
        let walks = EmakiWalks.moon(330, count: 2)
        let without = compositions(book(walks, now: 330))[0].month, with = compositions(book(walks, zodiac: .sidereal, now: 330))[0].month
        XCTAssertNil(without.sign)
        XCTAssertNil(without.element)
        XCTAssertNotNil(with.sign)
        XCTAssertNotNil(with.element)
    }

    func testAtMostThreeAccents() {
        let walks = EmakiWalks.moon(329, count: 12) + EmakiWalks.moon(330, count: 5) { walk, index in
            walk.line = EmakiWalks.loop
            walk.mark = index == 0 ? .extraordinary : .transformative
            walk.seekArrivals = 1
            walk.honorArrival = true
            walk.km = 30
        }
        let last = compositions(book(walks, now: 330))[1]
        XCTAssertEqual(EmakiAccent.due(in: last.month, scene: last.scene).count, 3)
    }

    func testPhotoThatIsGone_leavesNoFlower() {
        let book = book(EmakiWalks.moon(330, count: 1) { walk, _ in walk.photos = ["here", "gone"] }, now: 330)
        let month = book.composition(of: book.leaves[0]) { $0 == "here" ? [[214, 78, 62]] : nil }.month
        XCTAssertEqual(month.walks[0].photos, [[[214, 78, 62]]])
    }

    func testWalkersInTheSouth_getTheirOwnSeason() {
        func day(_ latitude: Double) -> Double {
            compositions(book(EmakiWalks.moon(330, count: 3) { walk, _ in walk.latitude = latitude }, now: 330))[0].month.dayOfYear
        }
        XCTAssertEqual(abs(day(40) - day(-40)), 182, accuracy: 2)
    }

    /// A walker's place is never part of what is painted, cached or compared.
    func testComposition_holdsNoCoordinates() throws {
        let walks = EmakiWalks.moon(330, count: 3) { walk, _ in
            walk.latitude = 40.123456
            walk.longitude = 7.654321
            walk.line = EmakiLine(EmakiWalks.fixes(EmakiWalks.circle(), latitude: 40.123456, longitude: 7.654321))
        }
        let data = try JSONEncoder().encode(compositions(book(walks, now: 330))[0]), text = try XCTUnwrap(String(bytes: data, encoding: .utf8))
        XCTAssertFalse(text.contains("40.12"))
        XCTAssertFalse(text.contains("7.65"))
    }

    func testBusyMoon_paintsFromSixtyWalks() throws {
        let walks = (0..<60).map { index in
            EmakiWalks.walk(EmakiWalks.day(0.1 + Double(index) * 0.45, of: 330)) { $0.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line }
        }
        XCTAssertNotNil(EmakiPainter.paint(compositions(book(walks, now: 330))[0]))
    }
}
