import XCTest
@testable import Pilgrim

final class EmakiPlacesTests: XCTestCase {
    private func walk(_ meters: [(east: Double, north: Double)], latitude: Double = 40, longitude: Double = 0) -> EmakiWalk {
        EmakiWalks.walk(.now) { $0.line = EmakiLine(EmakiWalks.fixes(meters, latitude: latitude, longitude: longitude)) }
    }

    /// Far east, where a degree of longitude is counted in the largest numbers.
    func testSameLoopFromAnotherGate_isTheSamePlace() {
        let walks = [walk(EmakiWalks.circle(), longitude: 139), walk(EmakiWalks.circle(from: 0.4), longitude: 139)]
        XCTAssertEqual(EmakiPlaces.numbered(walks), [0, 0])
    }

    func testOtherSideOfTheStreet_isTheSamePlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.circle()), walk(EmakiWalks.circle(radius: 320))]), [0, 0])
    }

    func testNextNeighborhood_isAnotherPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.circle()), walk(EmakiWalks.circle(east: 500))]), [0, 1])
    }

    /// The short walk lies wholly on the long one, but not the other way around.
    func testPartOfALongWalk_isAnotherPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.straight(4000)), walk(EmakiWalks.straight(1000))]), [0, 1])
    }

    func testLaterWalks_neverChangeEarlierNumbers() {
        let walks = [EmakiWalks.circle(), EmakiWalks.straight(), EmakiWalks.circle(), EmakiWalks.circle(east: 900)].map { walk($0) }
        let all = EmakiPlaces.numbered(walks)
        for count in 1...walks.count { XCTAssertEqual(EmakiPlaces.numbered(Array(walks.prefix(count))), Array(all.prefix(count))) }
    }

    func testWalkWithoutALine_hasNoPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([EmakiWalks.walk(.now)]), [nil])
    }
}
