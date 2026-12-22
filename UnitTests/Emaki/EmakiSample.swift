import CoreGraphics
import Foundation
@testable import Pilgrim

enum EmakiSample {
    /// A page of one color, with walk 0 in its top left tenth and the first released walk below that.
    static func painting() -> EmakiPainting {
        let context = CGContext(
            data: nil, width: 100, height: 150, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 150))
        var owners = EmakiOwnerMap()
        for row in 0..<15 {
            for column in 0..<10 {
                owners.claim(column: column, row: row, for: .walk(0))
                owners.claim(column: column, row: row + 15, for: .released(0))
            }
        }
        return EmakiPainting(image: context.makeImage()!, owners: owners)
    }
}
