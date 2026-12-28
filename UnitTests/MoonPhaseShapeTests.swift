import SwiftUI
import XCTest
@testable import Pilgrim

final class MoonPhaseShapeTests: XCTestCase {

    /// The share of the disc that is lit, and how much of that light is on its right half.
    private func drawn(illumination: Double, isWaxing: Bool) -> (lit: Double, onTheRight: Double) {
        let side = 100
        let path = MoonPhaseShape(illumination: illumination, isWaxing: isWaxing)
            .path(in: CGRect(x: 0, y: 0, width: side, height: side))
        var disc = 0.0, lit = 0.0, right = 0.0
        for x in 0..<side {
            for y in 0..<side {
                let point = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)
                guard hypot(point.x - 50, point.y - 50) < 50 else { continue }
                disc += 1
                guard path.contains(point) else { continue }
                lit += 1
                if point.x > 50 { right += 1 }
            }
        }
        return (lit / disc, lit == 0 ? 0 : right / lit)
    }

    func testAWaxingMoonIsLitOnTheRight() {
        XCTAssertGreaterThan(drawn(illumination: 0.15, isWaxing: true).onTheRight, 0.95)
        XCTAssertGreaterThan(drawn(illumination: 0.85, isWaxing: true).onTheRight, 0.5)
    }

    func testAWaningMoonIsLitOnTheLeft() {
        XCTAssertLessThan(drawn(illumination: 0.15, isWaxing: false).onTheRight, 0.05)
        XCTAssertLessThan(drawn(illumination: 0.85, isWaxing: false).onTheRight, 0.5)
    }

    func testAsMuchOfTheMoonIsDrawnAsIsLit() {
        for illumination in [0.1, 0.25, 0.5, 0.75, 0.9] {
            for isWaxing in [true, false] {
                XCTAssertEqual(drawn(illumination: illumination, isWaxing: isWaxing).lit, illumination, accuracy: 0.02)
            }
        }
    }
}
