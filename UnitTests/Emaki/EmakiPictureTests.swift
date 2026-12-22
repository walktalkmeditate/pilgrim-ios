import UIKit
import XCTest
@testable import Pilgrim

/// The limits come from measurement. Matching pictures average 0.001 to
/// 0.002 apart and two different scenes about 0.16. Do not raise a limit to
/// make a case pass: look at the attached picture first.
final class EmakiPictureTests: XCTestCase {
    private static let meanLimit = 0.006
    private static let worstLimit = 0.12

    func assertPictures(_ names: String..., line: UInt = #line) throws {
        for name in names {
            try autoreleasepool {
                let composition = try EmakiFixtures.composition(name)
                let painting = try XCTUnwrap(EmakiPainter.paint(composition), "\(name): no painting", line: line)
                let url = EmakiFixtures.directory.appendingPathComponent("reference/\(name).png")
                let result = try XCTUnwrap(EmakiPictureComparison(painting: painting, reference: url), name, line: line)
                if result.meanDifference > Self.meanLimit || result.worstDifference > Self.worstLimit {
                    let attachment = XCTAttachment(image: UIImage(cgImage: painting))
                    attachment.name = name
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
                XCTAssertLessThanOrEqual(result.meanDifference, Self.meanLimit, "\(name) mean", line: line)
                XCTAssertLessThanOrEqual(result.worstDifference, Self.worstLimit, "\(name) worst", line: line)
            }
        }
    }

    func testMoonWithoutWalks() throws {
        try assertPictures("no-walks")
    }

    func testMountainsOfReleasedWalks() throws {
        try assertPictures("released-only")
    }

    func testHighRange() throws {
        try assertPictures("range", "range-red-gold", "range-bloom-gate", "range-night")
    }

    func testLakeCountry() throws {
        try assertPictures("lakes", "lakes-red-gold", "lakes-bloom-gate", "lakes-night")
    }

    func testRiverValley() throws {
        try assertPictures("river", "river-red-gold", "river-bloom-gate", "river-night")
    }

    func testGreatTree() throws {
        try assertPictures("tree", "tree-red-gold", "tree-bloom-gate", "tree-night")
    }

    func testTreesOfTheYear() throws {
        try assertPictures("tree-pine-200", "tree-pine-10", "tree-willow-150", "tree-ginkgo-300", "tree-bare-20")
    }

    func testReturningLake() throws {
        try assertPictures("lake-3", "lake-7", "lake-12", "lake-42", "lake-77", "lake-108")
    }

    func testStillWater() throws {
        try assertPictures("still", "still-red-gold", "still-bloom-gate", "still-night")
    }

    func testNightOfLanterns() throws {
        try assertPictures("lanterns", "lanterns-red-gold", "lanterns-bloom-gate", "lanterns-night", "meteors")
    }

    func testGreatFlock() throws {
        try assertPictures("flock", "flock-red-gold", "flock-bloom-gate", "flock-night")
    }

    func testReedsInWind() throws {
        try assertPictures("reeds", "reeds-red-gold", "reeds-bloom-gate", "reeds-night")
    }

    func testBridgeInRain() throws {
        try assertPictures("rain", "rain-red-gold", "rain-bloom-gate", "rain-night")
    }

    func testSnowfield() throws {
        try assertPictures("snow", "snow-red-gold", "snow-bloom-gate", "snow-night")
    }

    func testFlowerMeadow() throws {
        try assertPictures("meadow", "meadow-red-gold", "meadow-bloom-gate", "meadow-night")
    }

    func testAvenueOfGates() throws {
        try assertPictures("gates", "gates-red-gold", "gates-bloom-gate", "gates-night")
    }

    func testVisitors() throws {
        try assertPictures("visitor-owl", "visitor-hare", "visitor-crane", "visitor-goose", "visitor-goat", "visitor-crow",
            "visitor-frog", "visitor-fox", "visitor-kite", "visitor-dragonfly", "visitor-deer", "visitor-turtle")
    }

    func testTurningDays() throws {
        try assertPictures("turning-spring", "turning-summer", "turning-fall", "turning-winter")
    }

    func testElements() throws {
        try assertPictures("element-fire", "element-earth", "element-air", "element-water")
    }

    func testRuleBreakers() throws {
        try assertPictures("eclipse-range", "eclipse-still", "blue-river")
    }
}
