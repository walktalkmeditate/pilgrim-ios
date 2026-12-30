import CoreLocation
import os
import XCTest
@testable import Pilgrim

@MainActor
final class InkHomeKeeperTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private var shelf: InkHomeShelf!
    private var reloads = 0
    private let now = EmakiWalks.hour(12, day: 5, of: 334)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        shelf = InkHomeShelf(folder: URL.temporaryDirectory.appending(path: "home-\(UUID().uuidString)"))
        fakes.walks = EmakiWalks.moon(334, count: 3) { walk, _ in walk.line = EmakiWalks.loop }
        reloads = 0
    }

    override func tearDown() async throws {
        fakes.files.clean()
        if let folder = shelf.folder { try? FileManager.default.removeItem(at: folder) }
    }

    private func keeper(_ studio: EmakiStudio, sizes: Set<InkHomeSize> = Set(InkHomeSize.allCases)) -> InkHomeKeeper {
        InkHomeKeeper(shelf: shelf, studio: studio, now: { self.now }, sizes: { sizes }, reload: { self.reloads += 1 })
    }

    private func refresh(_ keeper: InkHomeKeeper, _ studio: EmakiStudio, papers: (InkPaper, InkPaper) = (.light, .light)) async throws {
        let roll = try await studio.open(now: now)
        keeper.refresh(roll, on: InkLand(roll.book), papers: papers)
        await keeper.finish()
    }

    func testEverySizeInEveryLightAndOnlyOnce() async throws {
        let studio = fakes.studio(), keeper = keeper(studio)
        try await refresh(keeper, studio)
        XCTAssertEqual(fakes.homes.count, InkHomeSize.here.count * 6)
        XCTAssertEqual(Set(fakes.homes.prefix(InkHomeSize.here.count).map(\.light)).count, 1, "all sizes in the light it is now first")
        let note = shelf.note
        XCTAssertTrue(note.isOn)
        XCTAssertEqual(shelf.lights(.small, "light", land: note.land), Set(InkHomeLight.allCases))
        XCTAssertEqual(note.latitude, 40)
        let before = reloads
        try await refresh(keeper, studio)
        XCTAssertEqual(fakes.homes.count, InkHomeSize.here.count * 6, "nothing has changed")
        XCTAssertEqual(reloads, before)
    }

    func testAPhoneThatGoesDarkHasBothPapers() async throws {
        let studio = fakes.studio(), keeper = keeper(studio, sizes: [.small])
        try await refresh(keeper, studio, papers: (.light, .dark))
        XCTAssertEqual(shelf.lights(.small, "dark", land: shelf.note.land), Set(InkHomeLight.allCases))
        XCTAssertEqual([shelf.note.paper, shelf.note.darkPaper], ["light", "dark"])
    }

    /// Or a touch would do nothing for as long as no walk of this moon has left any.
    func testThereIsWaterToTouchBeforeTheFirstWalkOfAMoon() async throws {
        let studio = fakes.studio(), keeper = keeper(studio, sizes: [])
        try await refresh(keeper, studio)
        let lake = shelf.note.mirrors
        XCTAssertTrue(shelf.note.hasWater)
        XCTAssertEqual(Set(lake.keys), Set(InkHomeSize.here.map(\.rawValue)))
        fakes.walks = []
        try await refresh(keeper, studio)
        XCTAssertTrue(shelf.note.hasWater)
        XCTAssertEqual(Set(shelf.note.mirrors.keys), Set(lake.keys), "the moon lies on the pond, too")
        XCTAssertNotEqual(shelf.note.mirrors, lake)
    }

    /// Whoever adds the widget tomorrow finds their own land at once.
    func testWithoutAWidgetThereIsOneLightForTheDayAndOneForTheNight() async throws {
        let studio = fakes.studio(), keeper = keeper(studio, sizes: [])
        try await refresh(keeper, studio)
        for size in InkHomeSize.here { XCTAssertEqual(shelf.lights(size, "light", land: shelf.note.land), [.day, .night]) }
        XCTAssertTrue(shelf.note.isOn)
    }

    func testANewWalkBringsAnotherLandAndTheOldPicturesGo() async throws {
        let studio = fakes.studio(), keeper = keeper(studio, sizes: [])
        try await refresh(keeper, studio)
        let before = shelf.note.land
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.hour(9, day: 4, of: 334)) { ($0.line, $0.km, $0.mark) = (EmakiWalks.loop, 9, .transformative) })
        try await refresh(keeper, studio)
        XCTAssertNotEqual(shelf.note.land, before)
        XCTAssertFalse(shelf.names.contains { $0.hasPrefix(before) })
    }

    func testAWalkThatIsForgottenIsGoneFromTheHomeScreenToo() async throws {
        let folder = URL.temporaryDirectory.appending(path: "shelf-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let emaki = EmakiShelf(folder: folder, ledgerFile: EmakiLedgerFile(url: folder.appending(path: "ledger.json")), home: shelf)
        let studio = fakes.studio()
        try await refresh(keeper(studio), studio)
        XCTAssertFalse(shelf.names.isEmpty)
        emaki.forget(walksFrom: [now])
        XCTAssertTrue(shelf.names.isEmpty)
    }

    /// The walk may go in the very moment its picture is written.
    func testWhatIsWrittenAfterAWalkWasForgottenIsNotKept() {
        let before = fakes.shelf.edition
        var written = 0
        fakes.shelf.unlessForgotten(since: before) { written += 1 }
        XCTAssertEqual(written, 1)
        fakes.shelf.forget(walksFrom: [now])
        fakes.shelf.unlessForgotten(since: before) { written += 1 }
        XCTAssertEqual(written, 1)
    }

    /// What the widget shows was drawn hours ahead, and would stay without this.
    func testAWalkThatIsForgottenIsTakenOffTheHomeScreenAtOnce() async {
        let keeper = keeper(fakes.studio())
        fakes.shelf.forget(walksFrom: [now])
        for _ in 0..<100 where reloads == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(reloads, 1)
        _ = keeper
    }

    func testAPictureThatWasCutShortIsNone() {
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let image = EmakiWork.$asking.withValue(.init { asked.withLock { $0 += 1; return $0 < 2 } }) {
            InkCutOut.image(.init(x0: 0, y0: 0, x1: 50, y1: 50)) { $0.canvas.rows(0..<50) { _ in } }
        }
        XCTAssertNil(image, "it would be kept for good, half painted")
    }

    func testNothingFromBeforeAWalkWasForgottenIsKept() async throws {
        let studio = fakes.studio(), keeper = keeper(studio), roll = try await studio.open(now: now)
        fakes.shelf.forget(walksFrom: [now])
        keeper.refresh(roll, on: InkLand(roll.book), papers: (.light, .light))
        await keeper.finish()
        XCTAssertTrue(shelf.names.isEmpty)
    }

    func testAPaintingThatFailsLeavesTheWidgetAsItWas() async throws {
        fakes.fails = true
        let studio = fakes.studio(), keeper = keeper(studio)
        try await refresh(keeper, studio)
        XCTAssertFalse(shelf.note.isOn)
        XCTAssertEqual(reloads, 0)
    }

    func testTheWalkerIsAwayForTheLengthOfAWalk() {
        let keeper = keeper(fakes.studio())
        keeper.walk(true)
        XCTAssertEqual(shelf.note.walkingSince, now)
        keeper.walk(true)
        XCTAssertEqual(reloads, 1)
        keeper.walk(false)
        XCTAssertNil(shelf.note.walkingSince)
        XCTAssertEqual(reloads, 2)
    }

    func testInkOffIsOffAtOnce() async throws {
        let studio = fakes.studio(), keeper = keeper(studio, sizes: [])
        try await refresh(keeper, studio)
        keeper.turnOff(isSouthern: false, near: nil)
        XCTAssertFalse(shelf.note.isOn)
        XCTAssertEqual(shelf.note.latitude, 40, "still their sun")
        let before = reloads
        keeper.turnOff(isSouthern: false, near: nil)
        XCTAssertEqual(reloads, before)
    }

    /// Or night would fall at six all year, under a moon that is lit from the wrong side.
    func testWithoutInkTheWidgetStillHasTheirSunAndMoon() {
        let keeper = keeper(fakes.studio(), sizes: []), place = CLLocationCoordinate2D(latitude: -33.87, longitude: 151.21)
        keeper.turnOff(isSouthern: true, near: place)
        XCTAssertTrue(shelf.note.isSouthern)
        XCTAssertEqual([shelf.note.latitude, shelf.note.longitude], [-34, 151], "to a degree, and no more")
        XCTAssertEqual(reloads, 1)
        keeper.turnOff(isSouthern: true, near: place)
        XCTAssertEqual(reloads, 1)
    }

    func testLanternsForTheComingDays() {
        let calendar = InkYear.calendar, lastYear = calendar.date(byAdding: .year, value: -1, to: now)!, soon = calendar.date(byAdding: .day, value: 3, to: lastYear)!
        let walks = [EmakiWalks.walk(soon), EmakiWalks.walk(calendar.date(byAdding: .day, value: 200, to: lastYear)!)]
        let parts = calendar.dateComponents([.month, .day], from: soon)
        XCTAssertEqual(InkHomeKeeper.lanterns(walks, from: now), [InkHomeMoment.day(parts.month!, parts.day!): walks[0].id])
    }

    func testEverySizeIsPaintedAsLargeAsItMayBe() throws {
        let walk = EmakiBook.painted(EmakiWalks.walk(now) { $0.line = EmakiWalks.loop }, at: 0, sun: 12) { _ in nil }
        for size in InkHomeSize.allCases {
            let scene = InkHomeScene(
                land: .init(dayOfYear: 280, water: walk, mark: .init(trace: InkTrace(kind: .redTree), seed: 3)), size: size, paper: .dark, light: .dusk)
            let image = try XCTUnwrap(InkPainter.paint(scene))
            XCTAssertEqual(image.width, size.pixels)
            XCTAssertLessThan(image.width * image.height, 718_080, "the system refuses larger ones")
        }
        XCTAssertNotNil(InkPainter.wholeMoon())
        XCTAssertEqual(InkPainter.reflection().map { [$0.width, $0.height] }, [420, 520])
    }
}
