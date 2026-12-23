import CoreText
import UIKit
import XCTest
@testable import Pilgrim

final class SealWritingTests: XCTestCase {

    private let side = 512
    private let rust = UIColor(red: 0.63, green: 0.39, blue: 0.29, alpha: 1)

    private struct Pixel { let x: Double, y: Double, r: Double, g: Double, b: Double, a: Double }

    /// Every pixel with ink, with its place measured from the seal's center.
    private func ink(_ draw: (CGContext) -> Void) -> [Pixel] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .image { draw($0.cgContext) }
        return pixels(of: image).filter { $0.a > 0.2 }
    }

    private func pixels(of image: UIImage) -> [Pixel] {
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: side, height: side))
        return (0..<side * side).map { i in
            let p = (0..<4).map { Double(bytes[i * 4 + $0]) / 255 }
            let a = max(p[3], 0.001)
            return Pixel(x: Double(i % side) - 256, y: Double(i / side) - 256, r: p[0] / a, g: p[1] / a, b: p[2] / a, a: p[3])
        }
    }

    private func write(_ text: String, _ edge: SealRenderer.Edge) -> [Pixel] {
        ink { ctx in
            SealRenderer.drawTextAlongArc(
                ctx: ctx, text: text, font: CTFontCreateWithName("Helvetica" as CFString, 40, nil), color: rust,
                center: CGPoint(x: 256, y: 256), radius: 200, edge: edge)
        }
    }

    private func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(max(values.count, 1)) }

    func testTopWriting_isAtTheTop_andReadsLeftToRight() {
        let writing = write("L", .top)
        XCTAssertLessThan(mean(writing.map(\.y)), -180)
        XCTAssertLessThan(mean(writing.map(\.x)), 0, "the stem of an L is on its left")
        let middle = (writing.map(\.y).min()! + writing.map(\.y).max()!) / 2
        XCTAssertGreaterThan(mean(writing.map(\.y)), middle, "the foot of an L is below")
    }

    func testBottomWriting_isAtTheBottom_andReadsLeftToRight() {
        let writing = write("L", .bottom)
        XCTAssertGreaterThan(mean(writing.map(\.y)), 180)
        XCTAssertLessThan(mean(writing.map(\.x)), 0, "the stem of an L is on its left")
        let middle = (writing.map(\.y).min()! + writing.map(\.y).max()!) / 2
        XCTAssertGreaterThan(mean(writing.map(\.y)), middle, "the foot of an L is below")
    }

    func testWords_runLeftToRight_onBothEdges() {
        for edge in [SealRenderer.Edge.top, .bottom] {
            let dotsThenBlock = write(".....MMMMM", edge)
            XCTAssertGreaterThan(mean(dotsThenBlock.map(\.x)), 20, "\(edge)")
        }
    }

    func testWriting_isTheInkOfTheSeal() {
        let solid = write("PILGRIM", .top).filter { $0.a > 0.95 }
        XCTAssertFalse(solid.isEmpty)
        XCTAssertEqual(mean(solid.map(\.r)), 0.63, accuracy: 0.03)
        XCTAssertEqual(mean(solid.map(\.b)), 0.29, accuracy: 0.03)
    }

    // MARK: - Weather

    private func seal(weather: String?) -> Data {
        let geometry = SealGeometry(bytes: (0..<32).map { UInt8($0 * 7) }, size: CGFloat(side), meditateRatio: 0, talkRatio: 0)
        return SealRenderer.render(input: SealRenderer.Input(
            geometry: geometry, color: rust, season: "Spring", year: 2026, timeOfDay: "Morning",
            displayDistance: "5.0", unitLabel: "KM", routePoints: nil, wayPoints: nil, altitudes: nil,
            weatherCondition: weather, weatherSeed: 7), size: CGFloat(side)).pngData()!
    }

    /// The seal once looked for "rain", a name no walk is ever saved with.
    func testEveryKindOfRain_marksTheSeal() {
        let dry = seal(weather: WeatherCondition.clear.rawValue)
        for wet in [WeatherCondition.lightRain, .heavyRain, .thunderstorm, .snow, .wind] {
            XCTAssertNotEqual(seal(weather: wet.rawValue), dry, wet.rawValue)
        }
        XCTAssertEqual(seal(weather: WeatherCondition.fog.rawValue), dry)
    }
}
