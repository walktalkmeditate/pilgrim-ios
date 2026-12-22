import CoreGraphics
import XCTest
@testable import Pilgrim

final class EmakiPhotoColorsTests: XCTestCase {
    /// Bands of color from top to bottom, each with its share of the height.
    private func photo(_ bands: [(share: CGFloat, red: CGFloat, green: CGFloat, blue: CGFloat)]) throws -> CGImage {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let sheet = try XCTUnwrap(CGContext(
            data: nil, width: 280, height: 280, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        var y: CGFloat = 0
        for band in bands {
            sheet.setFillColor(CGColor(srgbRed: band.red, green: band.green, blue: band.blue, alpha: 1))
            sheet.fill(CGRect(x: 0, y: y, width: 280, height: band.share * 280))
            y += band.share * 280
        }
        return try XCTUnwrap(sheet.makeImage())
    }

    func testSmallRedFlowerInALargeMeadow_comesFirst() throws {
        let colors = try XCTUnwrap(EmakiPhotoColors.colors(of: photo([(0.8, 0.3, 0.6, 0.25), (0.2, 0.85, 0.2, 0.2)])))
        XCTAssertEqual(colors.count, 2)
        XCTAssertGreaterThan(colors[0][0], 200)
        XCTAssertLessThan(colors[0][1], 80)
    }

    func testGrayPhoto_hasNoColors() throws {
        XCTAssertNil(EmakiPhotoColors.colors(of: try photo([(1, 0.5, 0.5, 0.5)])))
    }
}
