import CoreGraphics
import Foundation
import ImageIO

/// Compares a painting with its 100 x 150 reference picture. Core Graphics
/// and the browser smooth stroke edges differently, so single pixels may
/// differ while the picture is the same.
struct EmakiPictureComparison {
    let meanDifference: Double
    let worstDifference: Double

    init?(painting: CGImage, reference url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let reference = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let expected = Self.bytes(of: reference), let actual = Self.bytes(of: painting),
              painting.width == reference.width * 10, painting.height == reference.height * 10 else { return nil }
        var total = 0.0, worst = 0.0
        for y in 0..<reference.height {
            for x in 0..<reference.width {
                for channel in 0..<3 {
                    var sum = 0
                    for dy in 0..<10 {
                        for dx in 0..<10 {
                            sum += Int(actual[((y * 10 + dy) * painting.width + x * 10 + dx) * 4 + channel])
                        }
                    }
                    let wanted = Double(expected[(y * reference.width + x) * 4 + channel])
                    let difference = abs(Double(sum) / 100 - wanted) / 255
                    total += difference
                    worst = max(worst, difference)
                }
            }
        }
        meanDifference = total / Double(reference.width * reference.height * 3)
        worstDifference = worst
    }

    private static func bytes(of image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? bytes : nil
    }
}
