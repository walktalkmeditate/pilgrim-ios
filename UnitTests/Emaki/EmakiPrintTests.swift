import XCTest
@testable import Pilgrim

final class EmakiPrintTests: XCTestCase {
    private func pixel(_ image: UIImage, _ x: Int, _ y: Int) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let picture = try XCTUnwrap(image.cgImage)
        context.draw(picture, in: CGRect(x: -x, y: y - picture.height + 1, width: picture.width, height: picture.height))
        return Array(bytes[0..<3])
    }

    func testSeal_comesOnlyWhenTheMoonHasEnded() throws {
        let painting = EmakiSample.painting(), size = EmakiPrint.size
        let corner = (x: Int(size.width - EmakiPrint.margin) - 68, y: Int(size.height) - 75 + 30)
        for isFinished in [true, false] {
            let image = EmakiPrint.image(of: painting, name: "Beaver Moon", isFinished: isFinished), color = try pixel(image, corner.x, corner.y)
            XCTAssertEqual(image.size, size)
            XCTAssertEqual(color[0] > 130 && color[1] < 100, isFinished, "\(color)")
        }
    }

    /// Wide color would double its size, and some apps show it washed out.
    func testPicture_isPlainEightBitColor() throws {
        let image = EmakiPrint.image(of: EmakiSample.painting(), name: "Beaver Moon", isFinished: true)
        XCTAssertEqual(try XCTUnwrap(image.cgImage).bitsPerComponent, 8)
        XCTAssertEqual(image.cgImage?.colorSpace?.isWideGamutRGB, false)
    }
}
