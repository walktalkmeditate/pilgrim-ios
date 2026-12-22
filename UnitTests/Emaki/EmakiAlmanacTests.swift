import XCTest
@testable import Pilgrim

final class EmakiAlmanacTests: XCTestCase {
    private func date(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    func testSunHeight_isHighAtNoonAndLowAtMidnight() {
        let walks = [12.0, 0].map { EmakiWalks.walk(EmakiWalks.hour($0, day: 3, of: 330)) }, heights = EmakiAlmanac.sunHeights(walks)
        XCTAssertGreaterThan(heights[0], 20)
        XCTAssertLessThan(heights[1], EmakiAlmanac.night)
    }

    func testWalkWithoutALocation_borrowsTheNearestInTime() {
        let near = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 330), longitude: 135)
        let far = EmakiWalks.walk(EmakiWalks.hour(12, day: 20, of: 330), longitude: 0)
        let released = EmakiWalks.walk(near.start.addingTimeInterval(86_400), latitude: nil, longitude: nil) { $0.isReleased = true }
        let heights = EmakiAlmanac.sunHeights([near, released, far])
        XCTAssertEqual(heights[1], heights[0], accuracy: 2)
    }

    /// Walking in another country next month must not move the sun in a finished moon.
    func testWalkWithoutALocation_neverBorrowsFromALaterMoon() {
        let near = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 330))
        let released = EmakiWalks.walk(EmakiWalks.hour(12, day: 28, of: 330), latitude: nil, longitude: nil) { $0.isReleased = true }
        let abroad = EmakiWalks.walk(EmakiWalks.hour(12, day: 1, of: 331, longitude: 120), longitude: 120)
        XCTAssertEqual(EmakiAlmanac.sunHeights([near, released, abroad])[1], EmakiAlmanac.sunHeights([near, released])[1])
    }

    func testFirstWalksAllReleased_borrowFromTheFirstWalkWithALocation() {
        let released = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 330, longitude: 135), latitude: nil, longitude: nil) { $0.isReleased = true }
        let first = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 333), longitude: 135)
        let abroad = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 335))
        XCTAssertGreaterThan(EmakiAlmanac.sunHeights([released, first, abroad])[0], 20)
    }

    func testTurningColors_matchTheAssets() throws {
        for marker in [SeasonalMarker.springEquinox, .summerSolstice, .autumnEquinox, .winterSolstice] {
            let color = try XCTUnwrap(marker.uiColor).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            var (red, green, blue) = (CGFloat(0), CGFloat(0), CGFloat(0))
            color.getRed(&red, green: &green, blue: &blue, alpha: nil)
            let expected = [red, green, blue].map { Double(($0 * 255).rounded()) }
            XCTAssertEqual(EmakiAlmanac.turningColor(marker), expected, "\(marker)")
        }
    }

    func testEclipse_onlyWhenTheMoonIsCovered() throws {
        XCTAssertTrue(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2026-03-03T09:00:00Z"))))
        XCTAssertFalse(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2026-03-05T09:00:00Z"))))
        XCTAssertFalse(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2027-02-20T20:00:00Z"))), "penumbral")
    }

    /// Full moons on May 1 and May 31, 2026.
    func testBlueMoon_isTheSecondInOneMonth() throws {
        let may = LunationCalendar.lunation(containing: try date("2026-05-31T09:00:00Z"))
        XCTAssertTrue(EmakiAlmanac.isBlueMoon(may, longitude: 0))
        XCTAssertFalse(EmakiAlmanac.isBlueMoon(LunationCalendar.lunation(at: may.index - 1), longitude: 0))
        XCTAssertFalse(EmakiAlmanac.isBlueMoon(LunationCalendar.lunation(at: may.index + 1), longitude: 0))
    }

    func testMeteors_onlyAtNight() throws {
        let walk = EmakiWalks.walk(try date("2026-08-12T23:00:00Z"))
        XCTAssertTrue(EmakiAlmanac.hasMeteors(walk, sun: -20))
        XCTAssertFalse(EmakiAlmanac.hasMeteors(walk, sun: 20))
    }

    func testSouthernSeason_isHalfAYearAway() {
        let moon = LunationCalendar.lunation(at: 330)
        let north = EmakiAlmanac.dayOfYear(moon, longitude: 0, isSouthern: false)
        let south = EmakiAlmanac.dayOfYear(moon, longitude: 0, isSouthern: true)
        XCTAssertEqual(abs(north - south), 182, accuracy: 2)
    }

    /// Two half years are not quite a year, and every day must stay on the calendar.
    func testDayOfYear_staysInTheYear() {
        for index in 320..<345 {
            for isSouthern in [false, true] {
                let day = EmakiAlmanac.dayOfYear(LunationCalendar.lunation(at: index), longitude: 179, isSouthern: isSouthern)
                XCTAssertTrue((1...366).contains(day))
            }
        }
    }

    /// The full moon stands opposite the sun: in Cancer or Leo while the sun is in Capricorn.
    func testSign_isWhereTheFullMoonStands() throws {
        let january = LunationCalendar.lunation(containing: try date("2027-01-15T00:00:00Z"))
        let sign = try XCTUnwrap(EmakiAlmanac.sign(january, .tropical))
        XCTAssertTrue([.cancer, .leo].contains(sign), "\(sign)")
    }
}
