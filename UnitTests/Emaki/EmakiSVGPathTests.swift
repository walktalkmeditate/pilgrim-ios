import XCTest
@testable import Pilgrim

final class EmakiSVGPathTests: XCTestCase {
    func testLinesAndCurves() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M10 20L30 20C30 40 10 40 10 20Z"))
        XCTAssertEqual(path.boundingBoxOfPath.minX, 10, accuracy: 0.001)
        XCTAssertEqual(path.boundingBoxOfPath.width, 20, accuracy: 0.001)
        XCTAssertTrue(path.contains(CGPoint(x: 20, y: 25)))
    }

    func testRelativeLine() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M43 60l0 5"))
        XCTAssertEqual(path.currentPoint, CGPoint(x: 43, y: 65))
    }

    func testFullCircle_hangsBelowItsStart() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M40 24A11 11 0 1 0 40.1 24Z"))
        XCTAssertTrue(path.contains(CGPoint(x: 40, y: 35)))
        XCTAssertFalse(path.contains(CGPoint(x: 40, y: 20)))
        XCTAssertEqual(path.boundingBoxOfPath.height, 22, accuracy: 0.3)
    }

    func testBrokenData_isNil() {
        XCTAssertNil(EmakiSVGPath.path("M10"))
        XCTAssertNil(EmakiSVGPath.path("L10 10"))
        XCTAssertNil(EmakiSVGPath.path("M1 1X2 2"))
    }
}
