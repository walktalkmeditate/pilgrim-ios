import XCTest
@testable import Pilgrim

final class InkSpreadTests: XCTestCase {
    private let page = InkSpread(from: 170, 260, height: 430)
    private var both: [InkSpread] {
        let lake = (0..<160).map { step -> (x: Double, y: Double) in
            let turn = Double(step) / 25.5
            return (x: 100 + 60 * cos(turn), y: 200 + 30 * sin(turn))
        }
        return [page, InkSpread(along: lake, height: 300, seed: 7)]
    }

    func testItBeginsAtTheFingerAndReachesEverySpot() {
        XCTAssertLessThan(page.arrivals[260 * 200 + 170], 0.01)
        for spread in both {
            XCTAssertEqual(Set(spread.covered(at: 0)), [0], "nothing yet")
            XCTAssertEqual(Set(spread.covered(at: 1)), [255], "nothing is left out")
        }
    }

    func testItNeverGoesBack() {
        for spread in both {
            var before = spread.covered(at: 0)
            for step in 1...20 {
                let now = spread.covered(at: Double(step) / 20)
                XCTAssertTrue(zip(before, now).allSatisfy { $0 <= $1 })
                before = now
            }
        }
    }

    /// Along the lake first, in the direction it was walked.
    func testItGoesTheWayThatWasWalked() {
        let line = (0..<100).map { (x: 20 + Double($0) * 1.6, y: 150.0) }, spread = InkSpread(along: line, height: 300)
        func arrival(_ x: Int) -> Float { spread.arrivals[150 * 200 + x] }
        XCTAssertLessThan(arrival(30), arrival(90))
        XCTAssertLessThan(arrival(90), arrival(170))
        XCTAssertLessThan(arrival(170), spread.arrivals[2 * 200 + 170], "the paper far from the way comes after it")
    }

    func testTheRimIsOnlyWhereTheInkJustArrived() {
        for spread in both {
            let rim = spread.rim(at: 0.5)
            XCTAssertTrue(rim.contains { $0 > 60 })
            for (arrival, wet) in zip(spread.arrivals, rim) where arrival > 0.5 || arrival < 0.33 { XCTAssertEqual(wet, 0) }
        }
        XCTAssertEqual(Set(page.rim(at: 0)), [0])
    }

    func testTheSameWalkSpreadsTheSameWay() {
        XCTAssertEqual(InkSpread(from: 170, 260, height: 430).arrivals, page.arrivals)
    }
}
