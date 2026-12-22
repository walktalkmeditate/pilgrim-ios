import XCTest
@testable import Pilgrim

final class EmakiPaletteTests: XCTestCase {
    private var probes: [String: [[String: Any]]] = [:]

    override func setUpWithError() throws { probes = try EmakiFixtures.probes() }

    private func rows(_ name: String) throws -> [[String: Any]] {
        let found = try XCTUnwrap(probes[name])
        XCTAssertFalse(found.isEmpty)
        return found
    }

    private func number(_ row: [String: Any], _ key: String) throws -> Double { try XCTUnwrap(row[key] as? Double) }

    private func assertPigment(_ actual: EmakiPigment, _ row: [String: Any], _ key: String, line: UInt = #line) throws {
        let expected = try XCTUnwrap(row[key] as? [Double])
        for channel in 0..<3 { XCTAssertEqual(actual[channel], expected[channel], accuracy: 1e-12, key, line: line) }
    }

    func testChance_repeatsTheReferenceStream() throws {
        for row in try rows("rng") {
            let r = EmakiRandom(try XCTUnwrap(row["seed"] as? Int))
            for value in try XCTUnwrap(row["values"] as? [Double]) { XCTAssertEqual(r(), value, accuracy: 1e-12) }
        }
    }

    func testNoise_matchesTheReference() throws {
        for row in try rows("noise") {
            XCTAssertEqual(EmakiNoise.shared(try number(row, "x"), try number(row, "y")), try number(row, "value"), accuracy: 1e-12)
        }
        for row in try rows("fbm") {
            let octaves = try XCTUnwrap(row["octaves"] as? Int)
            let value = EmakiNoise.shared.fractal(try number(row, "x"), try number(row, "y"), octaves)
            XCTAssertEqual(value, try number(row, "value"), accuracy: 1e-12)
        }
    }

    func testGround_followsTheYear() throws {
        for row in try rows("year") {
            let ground = EmakiGround.on(day: try number(row, "day"))
            try assertPigment(ground.land, row, "pig")
            try assertPigment(ground.foot, row, "pig2")
            try assertPigment(ground.water, row, "water")
            try assertPigment(ground.leaf, row, "leaf")
            try assertPigment(ground.air, row, "air")
            try assertPigment(ground.high, row, "high")
        }
    }

    func testLight_followsTheSun() throws {
        for row in try rows("sky") {
            let light = EmakiLight.at(sun: try number(row, "sun"))
            try assertPigment(light.high, row, "top")
            try assertPigment(light.low, row, "low")
            XCTAssertEqual(light.density, try number(row, "d"), accuracy: 1e-12)
            XCTAssertEqual(light.reach, try number(row, "h"), accuracy: 1e-12)
            XCTAssertEqual(light.glow, try number(row, "d2"), accuracy: 1e-12)
            XCTAssertEqual(light.stars, try number(row, "dust"), accuracy: 1e-12)
        }
    }

    func testPhotoColors_becomePigments() throws {
        for row in try rows("pigment") {
            let rgb = try XCTUnwrap(row["rgb"] as? [Double])
            try assertPigment(EmakiInk.matching(red: rgb[0], green: rgb[1], blue: rgb[2]), row, "value")
        }
    }
}
