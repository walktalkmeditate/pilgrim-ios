import CoreGraphics
import Foundation

/// Finds the two colors a photo would leave as a flower.
enum EmakiPhotoColors {
    private struct Pile { var weight = 0.0, sum = SIMD3<Double>.zero }

    /// Nil when nothing in the photo has a color of its own.
    static func colors(of photo: CGImage) -> [[Double]]? {
        let side = 28
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let sheet = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        sheet.interpolationQuality = .medium
        sheet.draw(photo, in: CGRect(x: 0, y: 0, width: side, height: side))
        // The pixels live only as long as the sheet.
        defer { withExtendedLifetime(sheet) {} }
        guard let data = sheet.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var piles = [Pile](repeating: Pile(), count: 18)
        for pixel in 0..<side * side {
            let color = SIMD3(Double(data[pixel * 4]), Double(data[pixel * 4 + 1]), Double(data[pixel * 4 + 2]))
            let most = color.max(), range = most - color.min()
            if most < 60 || range < 38 { continue }
            let hue = hue(of: color, most: most, range: range), depth = range / most
            // Leaves and sky fill most photos. Held back, they leave room for what the walker stopped for.
            let interest = (1..<2.9).contains(hue) ? 0.12 : ((3..<4.25).contains(hue) ? 0.3 : 1)
            let weight = depth * depth * pow(most / 255, 1.5) * interest, pile = min(17, Int(hue * 3))
            piles[pile].weight += weight
            piles[pile].sum += color * weight
        }
        let found = piles.filter { $0.weight > 0 }.sorted { $0.weight > $1.weight }.prefix(2).map { $0.sum / $0.weight }
        return found.isEmpty ? nil : found.map { [$0.x.rounded(), $0.y.rounded(), $0.z.rounded()] }
    }

    /// 0 to 6: red, yellow, green, cyan, blue, magenta and back.
    private static func hue(of color: SIMD3<Double>, most: Double, range: Double) -> Double {
        if most == color.x {
            let hue = (color.y - color.z) / range
            return hue < 0 ? hue + 6 : hue
        }
        return most == color.y ? (color.z - color.x) / range + 2 : (color.x - color.y) / range + 4
    }
}
