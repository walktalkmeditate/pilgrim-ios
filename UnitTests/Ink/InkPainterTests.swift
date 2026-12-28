import XCTest
@testable import Pilgrim

final class InkPainterTests: XCTestCase {
    private let moon = 330

    private func land() -> InkLand {
        let walks = (0..<3).flatMap { index in
            EmakiWalks.moon(moon - index, count: 6 - index) { walk, number in
                walk.line = number % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line
                walk.km = Double(number) * 2
            }
        }
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon)))
    }

    /// The rows on both sides of an edge must be as alike as any two neighbors inside a page.
    func testNothingShowsWhereTwoPagesMeet() throws {
        let land = land()
        XCTAssertGreaterThan(land.pageCount, 2)
        for paper in [InkPaper.light, .dark] {
            for number in 1..<land.pageCount {
                let upper = try Rows(XCTUnwrap(InkPainter.paint(land.page(number, on: paper))))
                let lower = try Rows(XCTUnwrap(InkPainter.paint(land.page(number - 1, on: paper))))
                let edge = upper.difference(1499, to: lower, 0), inside = (1380..<1499).map { upper.difference($0, to: upper, $0 + 1) }.max() ?? 0
                XCTAssertLessThanOrEqual(edge, inside * 1.1 + 0.1, "\(paper) page \(number)")
            }
        }
    }

    /// Moonlight reaches beyond the moon's own sky, onto a page that has none of it.
    func testMoonlightHasNoEdgeEither() throws {
        let lands = (1...12).map { count in
            InkLand(EmakiBook(
                EmakiWalks.moon(moon - 1, count: count) + EmakiWalks.moon(moon, count: 4), ledger: EmakiLedger(), wishes: EmakiWishes(),
                now: EmakiWalks.day(28, of: moon)))
        }
        let land = try XCTUnwrap(lands.first { (1..<160).contains(InkPage.height - $0.moons[0].top.truncatingRemainder(dividingBy: InkPage.height)) })
        let number = Int(land.moons[0].top / InkPage.height)
        let above = try Rows(XCTUnwrap(InkPainter.paint(land.page(number + 1, on: .dark))))
        let below = try Rows(XCTUnwrap(InkPainter.paint(land.page(number, on: .dark))))
        let inside = (1380..<1499).map { above.difference($0, to: above, $0 + 1) }.max() ?? 0
        XCTAssertLessThanOrEqual(above.difference(1499, to: below, 0), inside * 1.1 + 0.1)
    }

    func testTheSamePageIsAlwaysTheSamePicture() throws {
        let page = land().page(1, on: .light)
        let one = try Rows(XCTUnwrap(InkPainter.paint(page))), two = try Rows(XCTUnwrap(InkPainter.paint(page)))
        XCTAssertEqual(one.bytes, two.bytes)
    }

    func testTheDarkPapersAreDarker() throws {
        let land = land()
        let means = try InkPaper.allCases.map { try Rows(XCTUnwrap(InkPainter.paint(land.page(1, on: $0)))).mean }
        XCTAssertGreaterThan(means[0], 200)
        XCTAssertLessThan(means[1], 110)
        XCTAssertLessThan(means[2], 90)
    }

    private struct Rows {
        let bytes: Data
        init(_ image: CGImage) throws { bytes = try XCTUnwrap(image.dataProvider?.data) as Data }
        /// Of the green channel alone.
        var mean: Double { stride(from: 1, to: bytes.count, by: 40).reduce(0.0) { $0 + Double(bytes[$1]) } / Double(bytes.count / 40) }
        func difference(_ row: Int, to other: Rows, _ otherRow: Int) -> Double {
            (0..<4000).reduce(0.0) { $0 + abs(Double(bytes[row * 4000 + $1]) - Double(other.bytes[otherRow * 4000 + $1])) } / 3000
        }
    }
}
