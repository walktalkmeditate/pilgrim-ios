import CoreGraphics
import Foundation

/// The paper lantern on the branch, dark by day and lit at dusk.
enum InkHangingLantern {
    /// Its thread is tied where the picture begins.
    static let frame = CGSize(width: 130, height: 160), body = CGSize(width: 86, height: 104)

    static func paint(isLit: Bool) -> CGImage? {
        InkCutOut.image(.init(x0: 0, y0: 0, x1: Double(frame.width), y1: Double(frame.height))) { stage in
            let x = Double(frame.width) / 2, y = 134.0, h = 104.0, brush = stage.brush, box = EmakiCanvas.Box(x0: 0, y0: 0, x1: Double(frame.width), y1: Double(frame.height))
            func at(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x + u * h, y - v * h) }
            let paper = CGMutablePath()
            paper.move(to: at(-0.24, 0.05))
            paper.addQuadCurve(to: at(-0.24, 0.95), control: at(-0.56, 0.5))
            paper.addLine(to: at(0.24, 0.95))
            paper.addQuadCurve(to: at(0.24, 0.05), control: at(0.56, 0.5))
            paper.closeSubpath()
            brush.setAlpha(1)
            brush.addPath(paper)
            brush.fillPath()
            stage.canvas.wipe(isLit ? EmakiPigment(1, 0.84, 0.53) : EmakiPigment(0.965, 0.935, 0.86), 1, box)
            if isLit {
                // Brightest where the flame is.
                for (reach, alpha) in [(0.3, 0.5), (0.2, 0.7), (0.11, 0.9)] {
                    brush.setAlpha(alpha)
                    stage.ellipse(x, y - h * 0.42, h * reach, h * reach * 1.3)
                    stage.canvas.wipe(EmakiPigment(1, 0.96, 0.8), 0.6, box)
                }
            }
            // Ribs of bamboo under the paper.
            brush.setAlpha(isLit ? 0.4 : 0.55)
            for v in stride(from: 0.2, through: 0.8, by: 0.15) {
                let wide = 0.24 + 0.32 * 2 * v * (1 - v)
                stage.taper(stage.curve(at(-wide, v), at(0, v - 0.045), at(wide, v)), from: 1.5, to: 1.5)
            }
            brush.setAlpha(0.9)
            brush.setLineWidth(2.2)
            brush.addPath(paper)
            brush.strokePath()
            stage.canvas.press(.rust.blended(.sumi, 0.4), 1.1, box, grain: 0.2)
            brush.setAlpha(1)
            for v in [0.02, 0.98] { stage.taper([at(-0.27, v), at(0.27, v)], from: 9, to: 9) }
            stage.taper([at(0, 1), CGPoint(x, 0)], from: 2.6, to: 2.6)
            stage.taper([at(0, 0), at(0.01, -0.2)], from: 5, to: 2)
            stage.canvas.press(.sumi.blended(.rust, 0.25), 1.3, box, grain: 0.15)
        }
    }
}
