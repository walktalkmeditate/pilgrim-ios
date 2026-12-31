import CoreGraphics
import Foundation

/// A picture with nothing behind it.
enum InkCutOut {
    /// Painted once on white and once on black. Where the two agree the paint is thick, and where they differ the land shows through.
    ///
    /// `shift` is how far left of its place the paint was put, where the canvas ends before the picture does.
    static func image(
        _ box: EmakiCanvas.Box, movedBy shift: Double = 0, light: EmakiPigment = .one, _ paint: (EmakiStage) -> Void
    ) -> CGImage? {
        let width = Int(box.x1 - box.x0), height = Int(box.y1 - box.y0), left = Int(box.x0 - shift), top = Int(box.y0)
        /// Only this part is kept, so that there is never more than one whole canvas.
        func painted(on color: EmakiPigment) -> [Float]? {
            guard let stage = InkPainter.stage() else { return nil }
            stage.canvas.fill(color)
            paint(stage)
            guard !stage.canvas.isAbandoned else { return nil }
            return (0..<height).flatMap { row in
                Array(UnsafeBufferPointer(start: stage.canvas.pixels + ((row + top) * EmakiCanvas.width + left) * 3, count: width * 3))
            }
        }
        guard let onWhite = painted(on: EmakiPigment(1, 1, 1)), let onBlack = painted(on: EmakiPigment(0, 0, 0)) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            for column in 0..<width {
                let from = (row * width + column) * 3, to = (row * width + column) * 4
                let through = (0..<3).reduce(0.0) { $0 + Double(onWhite[from + $1] - onBlack[from + $1]) } / 3
                for channel in 0..<3 { bytes[to + channel] = UInt8(255 * EmakiMath.clamp(Double(onBlack[from + channel]) * light[channel])) }
                bytes[to + 3] = UInt8(255 * EmakiMath.clamp(1 - through))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }
}
