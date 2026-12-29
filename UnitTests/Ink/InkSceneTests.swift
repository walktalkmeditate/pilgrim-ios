import XCTest
@testable import Pilgrim

final class InkSceneTests: XCTestCase {
    private let moon = 330

    private func scene(_ change: (inout EmakiWalk) -> Void = { _ in }, paper: InkPaper = .light) throws -> InkScene {
        let walks = EmakiWalks.moon(moon, count: 5) { walk, index in
            walk.line = EmakiWalks.loop
            if index == 2 { change(&walk) }
        }
        let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(20, of: moon))
        return try XCTUnwrap(InkScene(of: walks[2].id, in: EmakiRoll(book: book, edition: 0), on: InkLand(book), paper: paper))
    }

    func testItKnowsTheHourTheWaterAndWhatWasLeft() throws {
        let day = try scene { ($0.mark, $0.talkMinutes) = (.peaceful, 12) }
        XCTAssertGreaterThan(day.sunElevation, 10)
        XCTAssertEqual(day.trace?.kind, .pines)
        XCTAssertEqual(day.visits, 3)
        XCTAssertTrue(day.hasBirds)
        XCTAssertFalse(day.isDarkAbove)
        let night = try scene { $0.start = EmakiWalks.hour(23, day: 3, of: self.moon); $0.end = $0.start.addingTimeInterval(1800) }
        XCTAssertTrue(night.isDarkAbove)
        XCTAssertFalse(try scene { $0.talkMinutes = 1 }.hasBirds)
    }

    func testAReleasedWalkHasNone() {
        let walks = EmakiWalks.moon(moon, count: 2) { walk, index in if index == 0 { walk.isReleased = true } }
        let book = EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(20, of: moon)), roll = EmakiRoll(book: book, edition: 0)
        XCTAssertNil(InkScene(of: walks[0].id, in: roll, on: InkLand(book), paper: .light))
        XCTAssertNil(InkScene(of: UUID(), in: roll, on: InkLand(book), paper: .light))
        XCTAssertNotNil(InkScene(of: walks[1].id, in: roll, on: InkLand(book), paper: .light))
    }

    func testAWalkTooShortToDrawIsStillPainted() throws {
        let scene = try scene { $0.line = nil }
        XCTAssertFalse(scene.hasWater)
        XCTAssertNotNil(InkPainter.paint(scene))
    }

    /// The words below stand on bare paper, and no edge may show where the painting ends.
    func testItEndsInBarePaper() throws {
        for paper in InkPaper.allCases {
            let image = try XCTUnwrap(InkPainter.paint(try scene(paper: paper))), bytes = try XCTUnwrap(image.dataProvider?.data) as Data
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
            InkColors.paper(paper).getRed(&red, green: &green, blue: &blue, alpha: nil)
            for (channel, wanted) in [red, green, blue].enumerated() {
                let row = (0..<1000).map { Double(bytes[(1499 * 1000 + $0) * 4 + channel]) }
                XCTAssertEqual(row.reduce(0, +) / 1000, Double(wanted) * 255, accuracy: 5, "\(paper)")
            }
        }
    }
}
