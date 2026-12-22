import XCTest
@testable import Pilgrim

final class EmakiLineTests: XCTestCase {
    func testShortWalks_haveNoLine() {
        XCTAssertNil(EmakiLine([]))
        XCTAssertNil(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(90))))
        XCTAssertNil(EmakiLine(Array(EmakiWalks.fixes(EmakiWalks.straight()).prefix(19))))
    }

    func testRoute_has161PointsAndALongSideOfOne() throws {
        let route = try XCTUnwrap(EmakiWalks.line).route
        XCTAssertEqual(route.count, 161)
        XCTAssertEqual(abs(route[160][0] - route[0][0]), 1, accuracy: 1e-6)
    }

    /// The same walk to the east and to the northwest must look the same.
    func testRoute_losesItsDirection() throws {
        let east = try XCTUnwrap(EmakiWalks.line).route
        let northwest = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(heading: 135)))).route
        XCTAssertEqual(abs(east[0][0]), abs(northwest[0][0]), accuracy: 1e-3)
        XCTAssertEqual(northwest.map { abs($0[1]) }.max() ?? 1, 0, accuracy: 1e-3)
    }

    func testDateLine_isCrossedAndNotCircled() throws {
        let fixes = EmakiWalks.fixes(EmakiWalks.circle(), longitude: 180).map { fix in
            var fix = fix
            if fix.longitude > 180 { fix.longitude -= 360 }
            return fix
        }
        let line = try XCTUnwrap(EmakiLine(fixes))
        XCTAssertGreaterThan((line.route.map { $0[1] }.max() ?? 0) - (line.route.map { $0[1] }.min() ?? 0), 0.9, "still round")
        XCTAssertEqual(line.trail.shared(with: line.trail), 1)
    }

    func testPause_lingersWhereItHappened() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        for index in 31..<fixes.count { fixes[index].time += 600 }
        let dwell = try XCTUnwrap(EmakiLine(fixes)).dwell
        XCTAssertEqual(dwell[80], 4)
        XCTAssertEqual(dwell[20], 1, accuracy: 0.3)
    }

    /// A weak signal leaves fewer fixes than the line has steps.
    func testFewFixes_lingerNowhereOnASteadyWalk() throws {
        let sparse = EmakiWalks.fixes(EmakiWalks.straight()).enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let dwell = try XCTUnwrap(EmakiLine(sparse)).dwell
        for value in dwell { XCTAssertEqual(value, 1, accuracy: 0.1) }
    }

    func testProfile_followsTheHillAndIsNilOnTheFlat() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        XCTAssertNil(try XCTUnwrap(EmakiLine(fixes)).profile)
        for index in fixes.indices { fixes[index].altitude = 100 - abs(Double(index) - 30) }
        let profile = try XCTUnwrap(EmakiLine(fixes)?.profile)
        XCTAssertEqual(profile.count, 65)
        XCTAssertEqual(profile.max(), 1)
        XCTAssertGreaterThan(profile[32], 0.9)
    }

    func testPlacesThatCannotBeReal_areLeftOut() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        fixes[10].latitude = .nan
        fixes[11].longitude = 999
        XCTAssertTrue(try XCTUnwrap(EmakiLine(fixes)).route.joined().allSatisfy(\.isFinite))
    }
}
