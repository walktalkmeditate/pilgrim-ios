import CoreGraphics
import Foundation

/// The walker as pictures with nothing behind them, so that they can stand in front of any land.
enum InkWalker {
    /// Around the feet, for a walker of `height`.
    static let height = 240.0, frame = CGSize(width: 280, height: 320), feet = CGPoint(134, 298)
    static let steps = 8, seats = 3

    /// Standing first, then the steps, each a little further than the one before, and then the pictures of sitting down.
    static func paint(on paper: InkPaper, isNight: Bool) -> [CGImage]? {
        let across = 3, wide = Double(frame.width), tall = Double(frame.height)
        let sheet = InkCutOut.image(.init(x0: 0, y0: 0, x1: wide * Double(across), y1: tall * 4), light: light(on: paper, isNight: isNight)) { stage in
            for index in 0...steps + seats {
                let x = Double(index % across) * wide + Double(feet.x), y = Double(index / across) * tall + Double(feet.y)
                if index > steps {
                    stage.paintResting(x: x, y: y, height: height, depth: [0.4, 0.75, 1][index - steps - 1])
                } else {
                    stage.paintPilgrim(x: x, y: y, height: height, facing: 1, step: index == 0 ? nil : Double(index - 1) / Double(steps))
                }
            }
        }
        guard let sheet else { return nil }
        let frames = (0...steps + seats).compactMap { index in
            sheet.cropping(to: CGRect(origin: CGPoint(Double(index % across) * wide, Double(index / across) * tall), size: frame))
        }
        return frames.count == steps + seats + 1 ? frames : nil
    }

    private static func light(on paper: InkPaper, isNight: Bool) -> EmakiPigment {
        switch paper {
        case .light: isNight ? EmakiPigment(0.86, 0.9, 0.96) : .one
        case .dark: EmakiPigment(0.66, 0.68, 0.72)
        case .constellation: EmakiPigment(0.6, 0.61, 0.78)
        }
    }
}

extension EmakiStage {
    /// The walker on their way down to the ground, `depth` from 0 to 1, with the staff laid beside them at the end.
    fileprivate func paintResting(x: Double, y: Double, height h: Double, depth: Double) {
        let box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.4, x1: x + h * 1.1, y1: y + h * 0.3), lower = 0.31 * depth
        func at(_ a: Double, _ c: Double) -> CGPoint { CGPoint(x + a * h, y - c * h) }
        let robe = CGMutablePath()
        robe.move(to: at(-0.05, 0.74 - lower))
        robe.addQuadCurve(to: at(-0.21 - 0.13 * depth, 0.05 - 0.04 * depth), control: at(-0.24 - 0.03 * depth, 0.4 - lower * 0.7))
        robe.addQuadCurve(to: at(0.17 + 0.17 * depth, 0.05 - 0.04 * depth), control: at(0, 0.05 - 0.09 * depth))
        robe.addQuadCurve(to: at(0.08, 0.74 - lower), control: at(0.19 + 0.05 * depth, 0.45 - lower))
        robe.closeSubpath()
        brush.setAlpha(1)
        brush.addPath(robe)
        brush.fillPath()
        canvas.wipe(EmakiPigment(0.97, 0.955, 0.92), 0.95, box)
        brush.addPath(robe)
        brush.setLineWidth(max(0.8, h * 0.028))
        brush.strokePath()
        if depth < 0.6 {
            taper([at(-0.08, 0.1), at(-0.1, 0)], from: h * 0.07, to: h * 0.05)
            taper([at(0.08, 0.1), at(0.11, 0)], from: h * 0.07, to: h * 0.05)
            taper([at(0.02, 0.6 - lower), at(0.15, 0.46 - lower), at(0.27, 0.5 - lower)], from: h * 0.045, to: h * 0.03)
        } else {
            taper([at(0.05, 0.56 - lower), at(0.13, 0.42 - lower), at(0.02, 0.36 - lower)], from: h * 0.042, to: h * 0.03)
        }
        let fall = EmakiMath.smoothstep(0.3, 1, depth)
        taper([
            at(EmakiMath.mix(0.29, 0.6, fall), EmakiMath.mix(0.92, 0.02, fall)), at(EmakiMath.mix(0.25, -0.34, fall), EmakiMath.mix(0, -0.015, fall))
        ], from: h * 0.028, to: h * 0.024)
        canvas.press(.sumi, 1.5, box, grain: 0.25)

        let hat = CGMutablePath()
        hat.move(to: at(-0.31, 0.7 - lower))
        hat.addQuadCurve(to: at(0.02, 1.02 - lower), control: at(-0.06, 0.86 - lower))
        hat.addQuadCurve(to: at(0.34, 0.72 - lower), control: at(0.12, 0.86 - lower))
        hat.addQuadCurve(to: at(-0.31, 0.7 - lower), control: at(0.02, 0.63 - lower))
        brush.addPath(hat)
        brush.fillPath()
        canvas.wipe(canvas.paper, 0.95, box)
        brush.addPath(hat)
        brush.fillPath()
        canvas.press(EmakiPigment(0.14, 1.3, 1.45), 1.5, box, grain: 0.15)
    }
}
