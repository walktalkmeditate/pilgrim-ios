import XCTest
@testable import Pilgrim

final class WeatherKitRESTTests: XCTestCase {

    func testParse_plainNumberWindSpeed_convertsToMetersPerSecond() throws {
        let snapshot = try parse(windSpeed: "18.0")
        XCTAssertEqual(snapshot.windSpeed, 5.0, accuracy: 0.001)
    }

    func testParse_wholeNumberWindSpeed_isRead() throws {
        let snapshot = try parse(windSpeed: "18")
        XCTAssertEqual(snapshot.windSpeed, 5.0, accuracy: 0.001)
    }

    func testParse_nestedWindSpeed_convertsToMetersPerSecond() throws {
        let snapshot = try parse(windSpeed: #"{"value": 18.0, "unit": "km/h"}"#)
        XCTAssertEqual(snapshot.windSpeed, 5.0, accuracy: 0.001)
    }

    func testParse_strongWind_overridesClearCondition() throws {
        let snapshot = try parse(windSpeed: "43.2", conditionCode: "Clear")
        XCTAssertEqual(snapshot.condition, .wind)
    }

    func testParse_rainWithFreshWind_isHeavyRain() throws {
        let snapshot = try parse(windSpeed: "21.6", conditionCode: "Rain")
        XCTAssertEqual(snapshot.condition, .heavyRain)
    }

    private func parse(windSpeed: String, conditionCode: String = "MostlyClear") throws -> WeatherSnapshot {
        let json = """
        {"currentWeather": {"name": "CurrentWeather", "metadata": {"units": "m", "version": 1},
         "conditionCode": "\(conditionCode)", "humidity": 0.67, "temperature": 29.85,
         "windDirection": 56, "windGust": 25.64, "windSpeed": \(windSpeed)}}
        """
        return try XCTUnwrap(WeatherKitREST.shared.parseResponse(Data(json.utf8)))
    }
}
