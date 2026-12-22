import CoreGraphics
import Foundation

/// Where one walk is in a painting, as a soft mask a hundredth the size of the page.
enum EmakiPart {
    /// Opaque over what `owner` painted, clear elsewhere. Nil when it painted nothing that can be told apart.
    static func mask(of owner: EmakiOwner, in owners: EmakiOwnerMap) -> CGImage? {
        let columns = EmakiOwnerMap.columns, rows = EmakiOwnerMap.rows
        var cells = [Double](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns where owners.owner(column: column, row: row) == owner { cells[row * columns + column] = 1 }
        }
        guard cells.contains(1) else { return nil }
        // Spread first, so that blurring the edge does not eat into thin water.
        cells = spread(cells, columns, rows) { max($0, $1) }
        for _ in 0..<2 { cells = spread(cells, columns, rows) { $0 + $1 / 9 } }
        let bytes = Data(cells.flatMap { value -> [UInt8] in
            let alpha = UInt8((EmakiMath.clamp(value) * 255).rounded())
            return [alpha, alpha, alpha, alpha]
        })
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func spread(_ cells: [Double], _ columns: Int, _ rows: Int, _ add: (Double, Double) -> Double) -> [Double] {
        (0..<rows * columns).map { index in
            let row = index / columns, column = index % columns
            var value = 0.0
            for y in max(0, row - 1)...min(rows - 1, row + 1) {
                for x in max(0, column - 1)...min(columns - 1, column + 1) { value = add(value, cells[y * columns + x]) }
            }
            return value
        }
    }
}
