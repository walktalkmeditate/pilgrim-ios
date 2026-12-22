import XCTest
@testable import Pilgrim

final class EmakiPartTests: XCTestCase {
    private let owners = EmakiSample.painting().owners

    func testMask_coversTheWalkAndLittleElse() throws {
        let mask = try XCTUnwrap(EmakiPart.mask(of: .walk(0), in: owners)), bytes = try XCTUnwrap(mask.dataProvider?.data as Data?)
        func alpha(_ column: Int, _ row: Int) -> UInt8 { bytes[(row * 100 + column) * 4 + 3] }
        XCTAssertEqual([mask.width, mask.height], [100, 150])
        XCTAssertGreaterThan(alpha(4, 7), 250)
        XCTAssertEqual(alpha(20, 7), 0)
        XCTAssertTrue((1..<250).contains(alpha(11, 7)), "a soft edge")
    }

    func testWalkThatOwnsNothing_hasNoMask() { XCTAssertNil(EmakiPart.mask(of: .walk(1), in: owners)) }

    func testFingertip_findsTheNearestWalk() {
        XCTAssertEqual(owners.owner(near: 0.05, 0.05), .walk(0))
        XCTAssertEqual(owners.owner(near: 0.125, 0.05), .walk(0), "just beside it")
        XCTAssertEqual(owners.owner(near: 0.05, 0.11), .released(0))
        XCTAssertNil(owners.owner(near: 0.5, 0.5))
        XCTAssertEqual(owners.owner(near: -0.01, 0.05), .walk(0), "off the edge of the page")
        XCTAssertNil(owners.owner(near: 5, 5))
    }
}
