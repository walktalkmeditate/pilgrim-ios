import CoreGraphics
import Foundation

/// The walker as pictures with nothing behind them, so that they can stand in front of any land.
enum InkWalker {
    /// Around the feet, for a walker of `height`.
    static let height = 240.0, frame = CGSize(width: 280, height: 320), feet = CGPoint(134, 298)
    static let steps = 8

    /// Standing first, then the steps, each a little further than the one before.
    static func paint(on paper: InkPaper, isNight: Bool) -> [CGImage]? {
        let across = 3, wide = Double(frame.width), tall = Double(frame.height)
        let sheet = InkCutOut.image(.init(x0: 0, y0: 0, x1: wide * Double(across), y1: tall * 3), light: light(on: paper, isNight: isNight)) { stage in
            for index in 0...steps {
                stage.paintPilgrim(
                    x: Double(index % across) * wide + Double(feet.x), y: Double(index / across) * tall + Double(feet.y), height: height, facing: 1,
                    step: index == 0 ? nil : Double(index - 1) / Double(steps))
            }
        }
        guard let sheet else { return nil }
        let frames = (0...steps).compactMap { index in
            sheet.cropping(to: CGRect(origin: CGPoint(Double(index % across) * wide, Double(index / across) * tall), size: frame))
        }
        return frames.count == steps + 1 ? frames : nil
    }

    private static func light(on paper: InkPaper, isNight: Bool) -> EmakiPigment {
        switch paper {
        case .light: isNight ? EmakiPigment(0.86, 0.9, 0.96) : .one
        case .dark: EmakiPigment(0.66, 0.68, 0.72)
        case .constellation: EmakiPigment(0.6, 0.61, 0.78)
        }
    }
}
