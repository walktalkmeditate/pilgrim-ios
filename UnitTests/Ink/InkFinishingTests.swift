import XCTest
@testable import Pilgrim

@MainActor
final class InkFinishingTests: XCTestCase {
    private var fakes: EmakiStudioFakes!

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(334, count: 3) { walk, _ in walk.line = EmakiWalks.loop }
    }

    override func tearDown() async throws { fakes.files.clean() }

    /// The land without what the walk brought first, and then all of it.
    func testAFinishedWalkIsPaintedOnceBareAndOnceWhole() async throws {
        let finishing = InkFinishing(studio: fakes.studio())
        await finishing.paint(fakes.walks[2].id, on: .dark, now: EmakiWalks.day(20, of: 334))
        guard case let .painted(painted) = finishing.state else { return XCTFail("it was found") }
        XCTAssertEqual(painted.scene.paper, .dark)
        XCTAssertEqual(fakes.scenes, [true, false])
    }

    /// The screen after the walk is as usual then, without a hole at its top.
    func testWithoutItsPaintingThereIsNothing() async {
        let finishing = InkFinishing(studio: fakes.studio())
        await finishing.paint(UUID(), on: .light, now: EmakiWalks.day(20, of: 334))
        guard case .none = finishing.state else { return XCTFail("nothing is known of it") }
    }

    func testTheInvitationCarriesASmallPicture() async {
        let stamp = await InkFinishing.stamp(of: fakes.walks[1].id, on: .light, studio: fakes.studio(), now: EmakiWalks.day(20, of: 334))
        XCTAssertEqual(stamp?.width, 186)
        XCTAssertEqual(fakes.scenes, [false])
    }

    func testTheJournalInvitesOnlyOnceAndNotTooEarly() {
        XCTAssertTrue(InkInvitation.isDue(walks: 3, isOn: false, wasInvited: false))
        XCTAssertFalse(InkInvitation.isDue(walks: 2, isOn: false, wasInvited: false))
        XCTAssertFalse(InkInvitation.isDue(walks: 30, isOn: true, wasInvited: false))
        XCTAssertFalse(InkInvitation.isDue(walks: 30, isOn: false, wasInvited: true))
    }

    func testTheWayRunsAroundTheWater() throws {
        let book = EmakiBook(fakes.walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(20, of: 334))
        let scene = try XCTUnwrap(InkScene(of: fakes.walks[1].id, in: EmakiRoll(book: book, edition: 0), on: InkLand(book), paper: .light))
        let way = scene.way(in: 1000), water = scene.water
        XCTAssertEqual(way.map(\.x).min() ?? 0, water.x - water.width / 2, accuracy: 1)
        XCTAssertEqual(way.map(\.x).max() ?? 0, water.x + water.width / 2, accuracy: 1)
    }

    func testThePageOfTheChosenThemeIsPaintedFirst() async throws {
        let studio = fakes.studio(), journal = InkJournal(studio: studio), views = InkViews(studio: studio)
        await views.paint(.dark, of: journal)
        XCTAssertEqual(fakes.windows.count, 0, "nobody knows the walks yet")
        await journal.open(now: EmakiWalks.day(20, of: 334))
        await views.paint(.dark, of: journal, now: EmakiWalks.day(20, of: 334))
        XCTAssertEqual(fakes.windows.map(\.today.paper), [.dark, .light, .constellation])
        XCTAssertEqual(views.images.count, 3)
        await views.paint(.light, of: journal, now: EmakiWalks.day(20, of: 334).addingTimeInterval(60))
        XCTAssertEqual(fakes.windows.count, 3, "they are all there")
        await views.paint(.light, of: journal, now: EmakiWalks.day(20, of: 334).addingTimeInterval(3600))
        XCTAssertEqual(fakes.windows.count, 6, "and an hour later the light is another")
        views.forget()
        XCTAssertTrue(views.images.isEmpty)
        await views.paint(.light, of: journal, now: EmakiWalks.day(20, of: 334).addingTimeInterval(3600))
        XCTAssertEqual(views.images.count, 3)
    }
}
