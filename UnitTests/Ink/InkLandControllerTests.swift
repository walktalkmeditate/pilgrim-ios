import XCTest
@testable import Pilgrim

@MainActor
final class InkLandControllerTests: XCTestCase {
    private var fakes: [EmakiStudioFakes] = []
    private var window: UIWindow!

    override func setUp() async throws {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        window.isHidden = false
    }

    override func tearDown() async throws {
        window.rootViewController = nil
        window.isHidden = true
        fakes.forEach { $0.files.clean() }
    }

    private func shown(_ walks: [EmakiWalk], on side: InkLandController.Side = .journal) async throws -> (controller: InkLandController, land: InkLand) {
        let (controller, journal) = await opened(walks, on: side)
        return (controller, try XCTUnwrap(journal.land))
    }

    private func opened(_ walks: [EmakiWalk], on side: InkLandController.Side) async -> (controller: InkLandController, journal: InkJournal) {
        // Each studio paints one thing at a time, but two would not wait for each other.
        let fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = walks
        let journal = InkJournal(studio: fake.studio())
        await journal.open(now: EmakiWalks.day(20, of: 334))
        let controller = InkLandController(journal: journal, path: InkPath(journal: journal, studio: fake.studio()))
        controller.go(to: side, isSeen: false)
        window.rootViewController = controller
        window.layoutIfNeeded()
        return (controller, journal)
    }

    /// Before the first scroll, too.
    func testTheBranchKnowsTheWordsUnderItAsSoonAsTheJournalOpens() async throws {
        var lifts: Set<Double> = []
        for count in 4...9 {
            let (controller, land) = try await shown(EmakiWalks.moon(334, count: count) { walk, index in
                walk.line = index.isMultiple(of: 2) ? EmakiWalks.loop : nil
            })
            let unit = controller.view.bounds.width / EmakiCanvas.w
            // One screen of Path, and the clock, lie above the land.
            let top = window.bounds.height + window.safeAreaInsets.top
            let edge = land.height - (controller.scroll.contentOffset.y + controller.branch.bounds.height - top) / unit
            XCTAssertGreaterThan(controller.branch.bounds.height, 400)
            let words = land.words.filter { $0.right > InkBranch.reach }.map { $0.bottom - edge...$0.top - edge }
            XCTAssertEqual(controller.branch.wantedLift, InkBranch.lift(over: words) ?? 0, "\(count) walks")
            lifts.insert(controller.branch.wantedLift)
        }
        XCTAssertGreaterThan(lifts.count, 1, "at least one of these has words under the branch")
    }

    func testAfterAnotherTabItGoesOnFromWhereItWas() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 3)), branch = controller.branch
        branch.push(400)
        XCTAssertTrue(branch.isMoving)
        window.rootViewController = nil
        XCTAssertFalse(branch.isMoving, "nothing moves where nobody sees it")
        window.rootViewController = controller
        window.layoutIfNeeded()
        XCTAssertTrue(branch.isMoving, "or it would hang at a tilt")
    }

    func testPathIsTheFirstScreenAndTheJournalOneScreenDown() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8), on: .path)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0)
        XCTAssertTrue(controller.branch.isHidden, "the seal belongs to the Journal")
        controller.go(to: .journal, isSeen: false)
        XCTAssertEqual(controller.scroll.contentOffset.y, window.bounds.height, accuracy: 0.5)
        XCTAssertFalse(controller.branch.isHidden)
    }

    /// The system takes the land out of one tab before it puts it into the next, and just then the tab changes.
    func testTheRideWaitsUntilTheLandIsOnTheScreenAgain() async throws {
        let (controller, _) = try await shown(EmakiWalks.moon(334, count: 8), on: .path), end = window.bounds.height
        window.rootViewController = nil
        controller.go(to: .journal, isSeen: true)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0)
        window.rootViewController = controller
        window.layoutIfNeeded()
        var places: Set<CGFloat> = []
        for _ in 0..<300 where controller.scroll.contentOffset.y < end - 0.5 {
            try await Task.sleep(for: .milliseconds(10))
            places.insert(controller.scroll.contentOffset.y)
        }
        XCTAssertEqual(controller.scroll.contentOffset.y, end, accuracy: 0.5)
        XCTAssertGreaterThan(places.count, 10, "it is a way, and not a jump")
    }

    func testWithoutWalksThereIsOnlyPath() async {
        let (controller, _) = await opened([], on: .path)
        XCTAssertEqual(controller.scroll.contentSize.height, window.bounds.height)
        controller.go(to: .journal, isSeen: true)
        XCTAssertEqual(controller.scroll.contentOffset.y, 0)
    }

    func testANewWalkMovesNobody() async throws {
        let walks = EmakiWalks.moon(334, count: 16), fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = Array(walks.prefix(15))
        let studio = fake.studio(), journal = InkJournal(studio: studio), controller = InkLandController(journal: journal, path: InkPath(journal: journal, studio: studio))
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.go(to: .journal, isSeen: false)
        window.rootViewController = controller
        window.layoutIfNeeded()
        controller.scroll.contentOffset.y = 1100
        let before = try XCTUnwrap(journal.land).height
        fake.walks = walks
        await journal.open(now: EmakiWalks.day(20, of: 334))
        controller.view.setNeedsLayout()
        window.layoutIfNeeded()
        let grown = try XCTUnwrap(journal.land).height - before
        XCTAssertGreaterThan(grown, 100)
        XCTAssertEqual(controller.scroll.contentOffset.y, 1100 + grown * window.bounds.width / EmakiCanvas.w, accuracy: 1)
    }
}
