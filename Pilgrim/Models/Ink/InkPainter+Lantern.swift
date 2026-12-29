import CoreGraphics
import Foundation

/// A paper lantern afloat, for a walk on this day in another year. A picture with nothing behind it, because the water stays when
/// it goes.
enum InkFloatingLantern {
    static let frame = CGSize(width: 150, height: 190), waterline = CGPoint(75, 128)

    static func paint(isDark: Bool) -> CGImage? {
        InkCutOut.image(.init(x0: 0, y0: 0, x1: Double(frame.width), y1: Double(frame.height))) { stage in
            let x = Double(waterline.x), y = Double(waterline.y), h = 66.0, brush = stage.brush
            let box = EmakiCanvas.Box(x0: 0, y0: 0, x1: Double(frame.width), y1: Double(frame.height))
            func at(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x + u * h, y - v * h) }
            // Its light on the water, broken by the ripples.
            for step in 0..<5 {
                brush.setAlpha(0.55 - Double(step) * 0.09)
                stage.ellipse(x + (step.isMultiple(of: 2) ? 2 : -3), y + 10 + Double(step) * 9, h * (0.36 - Double(step) * 0.045), 2.4)
            }
            stage.canvas.wipe(EmakiPigment(1, 0.82, 0.48), isDark ? 0.8 : 0.95, box)
            let body = CGMutablePath()
            body.move(to: at(-0.3, 0.08))
            body.addQuadCurve(to: at(-0.27, 0.92), control: at(-0.36, 0.5))
            body.addLine(to: at(0.27, 0.92))
            body.addQuadCurve(to: at(0.3, 0.08), control: at(0.36, 0.5))
            body.closeSubpath()
            brush.setAlpha(1)
            brush.addPath(body)
            brush.fillPath()
            stage.canvas.wipe(EmakiPigment(1, 0.87, 0.6), 1, box)
            // Brightest where the flame is.
            brush.setAlpha(0.85)
            stage.ellipse(x, y - h * 0.4, h * 0.16, h * 0.24)
            stage.canvas.wipe(EmakiPigment(1, 0.97, 0.84), 0.9, box)
            brush.setAlpha(0.7)
            for v in [0.08, 0.92] { stage.taper([at(-0.3, v), at(0.3, v)], from: 3, to: 3) }
            for u in [-0.1, 0.1] { stage.taper(stage.curve(at(u, 0.08), at(u * 1.2, 0.5), at(u, 0.92)), from: 1.4, to: 1.4) }
            brush.addPath(body)
            brush.setLineWidth(2)
            brush.strokePath()
            stage.canvas.press(.rust.blended(.sumi, 0.35), 1.1, box, grain: 0.2)
            // The board that carries it.
            brush.setAlpha(1)
            stage.taper([at(-0.46, 0.03), at(0.46, 0.03)], from: 6, to: 6)
            stage.canvas.press(.sumi.blended(.rust, 0.3), 1.2, box, grain: 0.2)
        }
    }
}
