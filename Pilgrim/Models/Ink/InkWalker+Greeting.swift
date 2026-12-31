import CoreGraphics
import Foundation

extension InkWalker {
    static let greetings = 5

    /// From noticing somebody to the hat in the air.
    static func paintGreeting(on paper: InkPaper, isNight: Bool) -> [CGImage]? {
        let across = 3, wide = Double(frame.width), tall = Double(frame.height)
        let sheet = InkCutOut.image(.init(x0: 0, y0: 0, x1: wide * Double(across), y1: tall * 2), light: light(on: paper, isNight: isNight)) { stage in
            for index in 0..<greetings {
                stage.paintGreeting(
                    x: Double(index % across) * wide + Double(feet.x), y: Double(index / across) * tall + Double(feet.y), height: height,
                    greet: Double(index + 1) / Double(greetings))
            }
        }
        guard let sheet else { return nil }
        let frames = (0..<greetings).compactMap { index in
            sheet.cropping(to: CGRect(origin: CGPoint(Double(index % across) * wide, Double(index / across) * tall), size: frame))
        }
        return frames.count == greetings ? frames : nil
    }
}

extension EmakiStage {
    /// The walker as they notice somebody: the staff set down, the hat lifted off a little, and the face turned up. `greet` from 0 to 1.
    fileprivate func paintGreeting(x: Double, y: Double, height h: Double, greet: Double) {
        let box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.4, x1: x + h, y1: y + h * 0.3)
        func at(_ a: Double, _ c: Double) -> CGPoint { CGPoint(x + a * h, y - c * h) }
        let robe = CGMutablePath()
        robe.move(to: at(-0.05, 0.74))
        robe.addQuadCurve(to: at(-0.21, 0.05), control: at(-0.24, 0.4))
        robe.addLine(to: at(0.17, 0.05))
        robe.addQuadCurve(to: at(0.08, 0.74), control: at(0.19, 0.45))
        robe.closeSubpath()
        brush.setAlpha(1)
        brush.addPath(robe)
        brush.fillPath()
        // The head is only seen while the hat is up.
        let head = CGPath(ellipseIn: CGRect(x: x + 0.02 * h - 0.085 * h, y: y - 0.9 * h, width: 0.17 * h, height: 0.18 * h), transform: nil)
        brush.addPath(head)
        brush.fillPath()
        canvas.wipe(EmakiPigment(0.97, 0.955, 0.92), 0.95, box)
        for shape in [robe, head] {
            brush.addPath(shape)
            brush.setLineWidth(max(0.8, h * 0.028))
            brush.strokePath()
        }
        taper([at(-0.08, 0.1), at(-0.1, 0)], from: h * 0.07, to: h * 0.05)
        taper([at(0.08, 0.1), at(0.11, 0)], from: h * 0.07, to: h * 0.05)
        // The staff comes upright.
        taper([at(0.02, 0.6), at(0.15, 0.46), at(0.27 + 0.02 * greet, 0.5 + 0.03 * greet)], from: h * 0.045, to: h * 0.03)
        taper([at(0.29 + 0.01 * greet, 0.92 + 0.02 * greet), at(0.25 + 0.05 * greet, 0)], from: h * 0.028, to: h * 0.024)
        let up = 0.17 * greet, turn = -0.3 * greet
        func hat(_ a: Double, _ c: Double) -> CGPoint {
            let dx = a - 0.02, dy = c - 0.78
            return at(0.02 - 0.05 * greet + dx * cos(turn) - dy * sin(turn), 0.78 + up + dx * sin(turn) + dy * cos(turn))
        }
        if greet > 0.05 {
            let brim = hat(-0.24, 0.72)
            brush.setAlpha(1)
            taper([at(-0.06, 0.6), at(-0.2, 0.62 + 0.05 * greet), CGPoint(brim.x, brim.y)], from: h * 0.045, to: h * 0.03)
        }
        canvas.press(.sumi, 1.5, box, grain: 0.25)
        let shape = CGMutablePath()
        shape.move(to: hat(-0.31, 0.7))
        shape.addQuadCurve(to: hat(0.02, 1.02), control: hat(-0.06, 0.86))
        shape.addQuadCurve(to: hat(0.34, 0.72), control: hat(0.12, 0.86))
        shape.addQuadCurve(to: hat(-0.31, 0.7), control: hat(0.02, 0.63))
        brush.setAlpha(1)
        brush.addPath(shape)
        brush.fillPath()
        canvas.wipe(canvas.paper, 0.95, box)
        brush.addPath(shape)
        brush.fillPath()
        canvas.press(EmakiPigment(0.14, 1.3, 1.45), 1.5, box, grain: 0.15)
    }
}
