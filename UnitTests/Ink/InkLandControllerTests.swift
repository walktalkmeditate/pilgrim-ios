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

    private func shown(_ walks: [EmakiWalk]) async throws -> (controller: InkLandController, land: InkLand) {
        // Each studio paints one thing at a time, but two would not wait for each other.
        let fake = EmakiStudioFakes()
        fakes.append(fake)
        fake.walks = walks
        let journal = InkJournal(studio: fake.studio())
        await journal.open(now: EmakiWalks.day(20, of: 334))
        let controller = InkLandController(journal: journal)
        window.rootViewController = controller
        window.layoutIfNeeded()
        return (controller, try XCTUnwrap(journal.land))
    }

    /// Before the first scroll, too.
    func testTheBranchKnowsTheWordsUnderItAsSoonAsTheJournalOpens() async throws {
        var lifts: Set<Double> = []
        for count in 1...6 {
            let (controller, land) = try await shown(EmakiWalks.moon(334, count: count) { walk, index in
                walk.line = index.isMultiple(of: 2) ? EmakiWalks.loop : nil
            })
            let unit = controller.view.bounds.width / EmakiCanvas.w
            let edge = land.height - (controller.scroll.contentOffset.y + controller.branch.bounds.height) / unit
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
}
