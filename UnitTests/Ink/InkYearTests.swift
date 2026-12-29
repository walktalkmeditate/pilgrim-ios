import XCTest
@testable import Pilgrim

@MainActor
final class InkYearTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private var calendar = Calendar(identifier: .gregorian)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
    }

    override func tearDown() async throws { fakes.files.clean() }

    private func roll(_ walks: [EmakiWalk]) -> EmakiRoll {
        EmakiRoll(book: EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: walks.last?.end.addingTimeInterval(86400) ?? Date()), edition: 0)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    private func walk(_ start: Date, km: Double = 5, isReleased: Bool = false) -> EmakiWalk {
        EmakiWalk(id: UUID(), start: start, end: start.addingTimeInterval(3600), km: km, isReleased: isReleased, line: isReleased ? nil : EmakiWalks.loop)
    }

    func testAYearHasItsOwnWalksOnly() throws {
        let roll = roll([walk(date(2025, 12, 30)), walk(date(2026, 1, 2), km: 3), walk(date(2026, 1, 4), km: 9), walk(date(2026, 4, 20)), walk(date(2027, 1, 1))])
        XCTAssertEqual(InkYear.years(in: roll.book, calendar: calendar), [2025, 2026, 2027])
        let year = try XCTUnwrap(InkYear(2026, in: roll, colors: [:], calendar: calendar))
        XCTAssertEqual(year.walkCount, 3)
        XCTAssertEqual(year.km, 17)
        XCTAssertEqual(year.moons.first?.water?.km, 9, "the largest of its moon")
        XCTAssertEqual(year.moons.map(\.walks).reduce(0, +), 3)
        XCTAssertEqual(year.moons.first?.walks, 2)
        XCTAssertEqual(year.moons.last?.walks, 1)
        XCTAssertEqual(year.moons.count, 5, "the empty moons between them hang, too")
        XCTAssertNil(InkYear(2024, in: roll, colors: [:], calendar: calendar))
    }

    /// Whatever leaves the phone must not show where a released walk went.
    func testAReleasedWalkHasNoWater() throws {
        // As if its route had been left behind by mistake.
        var released = walk(date(2026, 3, 1), km: 30, isReleased: true)
        released.line = EmakiWalks.loop
        let both = try XCTUnwrap(InkYear(2026, in: roll([released, walk(date(2026, 3, 3), km: 2)]), colors: [:], calendar: calendar))
        XCTAssertEqual(both.moons[0].water?.km, 2)
        let year = try XCTUnwrap(InkYear(2026, in: roll([released, walk(date(2026, 3, 3), isReleased: true)]), colors: [:], calendar: calendar))
        XCTAssertNil(year.moons[0].water)
        XCTAssertTrue(year.pages(on: .light).allSatisfy(\.waters.isEmpty))
        XCTAssertEqual(year.walkCount, 2)
    }

    func testItIsAHangingScrollForOneWalkAndForThreeHundred() throws {
        let one = try XCTUnwrap(InkYear(2026, in: roll([walk(date(2026, 6, 1))]), colors: [:], calendar: calendar))
        XCTAssertEqual(one.height, 1500)
        let many = (0..<300).map { walk(date(2026, 1, 1).addingTimeInterval(Double($0) * 86400 * 1.2)) }
        let all = try XCTUnwrap(InkYear(2026, in: roll(many), colors: [:], calendar: calendar))
        XCTAssertTrue((12...14).contains(all.moons.count))
        XCTAssertTrue((4000...5200).contains(all.height), "\(all.height)")
        for page in all.pages(on: .light) {
            for (below, above) in zip(page.dots, page.dots.dropFirst()) { XCTAssertGreaterThan(above - below, 14, "no bead lies on another") }
        }
    }

    func testItsPagesAreJoinedFromTheBottomUp() async throws {
        fakes.walks = (0..<12).map { walk(date(2026, $0 + 1, 10)) }
        let studio = fakes.studio(), roll = try await studio.open(now: date(2026, 12, 20))
        let year = try XCTUnwrap(InkYear(2026, in: roll, colors: [:], calendar: calendar))
        let journal = InkJournal(studio: studio)
        await journal.open(now: date(2026, 12, 20))
        let years = InkYears(journal: journal, studio: studio)
        XCTAssertEqual(years.all, [2026])
        await years.look(at: 2026, on: .light)
        XCTAssertEqual(years.pictures[2026]?.width, 1000)
        XCTAssertEqual(years.pictures[2026]?.height, Int(year.height))
        XCTAssertEqual(years.finished, [2026])
        XCTAssertEqual(fakes.pages, Array(0..<year.pageCount))
        XCTAssertFalse(fakes.shelf.hasPage(year.pages(on: .light)[0], key: EmakiShelf.key(year.pages(on: .light)[0]) ?? ""), "or it would push a page of the Journal out")
        let old = await studio.passingImage(of: year.pages(on: .light)[0], edition: roll.edition - 1)
        XCTAssertNil(old, "a walk may be gone since then")
    }

    /// A walk was deleted while they were open.
    func testTheYearsAreReadAgainWhenAWalkIsGone() async throws {
        fakes.walks = [walk(date(2025, 6, 10)), walk(date(2026, 6, 10))]
        let studio = fakes.studio(), journal = InkJournal(studio: studio)
        await journal.open(now: date(2026, 12, 20))
        let years = InkYears(journal: journal, studio: studio), before = years.reading
        await years.look(at: 2026, on: .light)
        XCTAssertEqual(years.finished, [2026])
        fakes.shelf.forget(walksFrom: [fakes.walks[0].start])
        fakes.walks.removeFirst()
        // The journal hears of it and reads by itself.
        for _ in 0..<300 where years.reading == before { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotEqual(years.reading, before)
        await years.look(at: 2026, on: .light)
        XCTAssertEqual(years.all, [2026])
        XCTAssertEqual(years.finished, [2026])
    }

    func testItIsSharedWithoutWordsUnlessTheyAreWanted() throws {
        let picture = try XCTUnwrap(InkYear.joined([], height: 1500))
        let bare = InkYearPrint.image(of: picture, on: .light, words: nil), told = InkYearPrint.image(of: picture, on: .light, words: ("2026", "one walk"))
        XCTAssertEqual(bare.size, CGSize(width: 1120, height: 1620))
        XCTAssertGreaterThan(told.size.height, bare.size.height)
    }
}
