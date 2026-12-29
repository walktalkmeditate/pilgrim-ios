import CoreGraphics
import Foundation

extension CGPoint {
    init(_ x: Double, _ y: Double) { self.init(x: x, y: y) }
}

/// Working numbers for a patch of the page. Freed with the painting step that made it.
final class EmakiField {
    let values: UnsafeMutablePointer<Float>

    init(count: Int, filledWith value: Float) {
        values = .allocate(capacity: count)
        values.initialize(repeating: value, count: count)
    }

    init(copying source: UnsafeMutablePointer<Float>, count: Int) {
        values = .allocate(capacity: count)
        values.initialize(from: source, count: count)
    }

    deinit { values.deallocate() }
}

extension EmakiMath {
    /// Whole pixels from `from` up to `to`, kept between 0 and `limit`. Empty when they do not meet.
    static func span(_ from: Double, _ to: Double, limit: Int) -> Range<Int> {
        let lower = max(0, Int(from)), upper = min(limit, Int(to.rounded(.up)))
        return lower..<max(lower, upper)
    }
}

extension EmakiStage {
    var brush: CGContext { canvas.brush }

    /// A place across the page, mirrored when the moon hangs on the right.
    func across(_ distance: Double) -> Double { isLeft ? 0.5 + distance : 0.5 - distance }

    /// JavaScript's ellipse: center, radii, and a turn in radians.
    func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, turn: Double = 0) {
        var transform = CGAffineTransform(translationX: x, y: y).rotated(by: turn)
        brush.addPath(CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &transform))
        brush.fillPath()
    }

    func strokeCurve(from start: CGPoint, control: CGPoint, to end: CGPoint) {
        brush.move(to: start)
        brush.addQuadCurve(to: end, control: control)
        brush.strokePath()
    }

    /// One loaded stroke through the points, thinning or swelling as it goes.
    func taper(_ points: [CGPoint], from: Double, to: Double, belly: Double = 0) {
        brush.setLineCap(.round)
        let last = Double(points.count - 1)
        for index in points.indices.dropLast() {
            let q = Double(index) / last
            brush.setLineWidth(max(0.35, EmakiMath.mix(from, to, q) + belly * sin(q * .pi)))
            brush.move(to: points[index])
            brush.addLine(to: points[index + 1])
            brush.strokePath()
        }
    }

    func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, steps: Int = 12) -> [CGPoint] {
        (0...steps).map { step in
            let t = Double(step) / Double(steps), u = 1 - t
            let x = u * u * a.x + 2 * u * t * b.x + t * t * c.x
            let y = u * u * a.y + 2 * u * t * b.y + t * t * c.y
            return CGPoint(x, y)
        }
    }

    func wash(_ pigment: EmakiPigment, _ density: (Double, Double) -> Double) {
        let canvas = self.canvas
        canvas.rows(0..<EmakiCanvas.height) { row in
            for column in 0..<EmakiCanvas.width {
                let amount = density(Double(column), Double(row))
                if amount > 0.002 { canvas.ink(row * EmakiCanvas.width + column, amount, pigment) }
            }
        }
    }

    // MARK: - The walker

    func paintPilgrim(x: Double, y: Double, height h: Double, facing: Double, step: Double? = nil) {
        let turn = (step ?? 0) * 2 * .pi, swing = sin(turn), rise = step == nil ? 0 : cos(turn)
        func lift(_ amount: Double) -> Double { max(0, amount) * 0.045 }
        pilgrim = (x, y - h * 0.85, h * 0.5)
        let box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.4, x1: x + h, y1: y + h * 0.3)
        func at(_ a: Double, _ c: Double) -> CGPoint { CGPoint(x + a * h * facing, y - c * h) }
        let robe = CGMutablePath()
        robe.move(to: at(-0.05, 0.74))
        robe.addQuadCurve(to: at(-0.21 - 0.02 * swing, 0.05), control: at(-0.24 - 0.015 * swing, 0.4))
        robe.addLine(to: at(0.17 + 0.012 * swing, 0.05))
        robe.addQuadCurve(to: at(0.08, 0.74), control: at(0.19, 0.45))
        robe.closeSubpath()
        brush.setAlpha(1)
        brush.addPath(robe)
        brush.fillPath()
        canvas.wipe(EmakiPigment(0.97, 0.955, 0.92), 0.95, box)
        brush.addPath(robe)
        brush.setLineWidth(max(0.8, h * 0.028))
        brush.strokePath()
        let far = step == nil ? (x: -0.1, y: 0) : (x: -0.03 + 0.1 * swing, y: lift(rise))
        let near = step == nil ? (x: 0.11, y: 0) : (x: 0.04 - 0.1 * swing, y: lift(-rise))
        taper([at(far.x * 0.5 - 0.03, 0.1), at(far.x, far.y)], from: h * 0.07, to: h * 0.05)
        taper([at(near.x * 0.5 + 0.025, 0.1), at(near.x, near.y)], from: h * 0.07, to: h * 0.05)
        taper([at(0.02, 0.6), at(0.15 + 0.02 * swing, 0.46), at(0.27 + 0.03 * swing, 0.5)], from: h * 0.045, to: h * 0.03)
        let staff = step == nil ? 0.25 : 0.26 + 0.09 * swing
        taper([at(0.29 + 0.03 * swing, 0.92), at(staff, lift(rise) * 0.7)], from: h * 0.028, to: h * 0.024)
        canvas.press(.sumi, 1.5, box, grain: 0.25)

        let hat = CGMutablePath()
        hat.move(to: at(-0.31, 0.7))
        hat.addQuadCurve(to: at(0.02, 1.02), control: at(-0.06, 0.86))
        hat.addQuadCurve(to: at(0.34, 0.72), control: at(0.12, 0.86))
        hat.addQuadCurve(to: at(-0.31, 0.7), control: at(0.02, 0.63))
        brush.setAlpha(1)
        brush.addPath(hat)
        brush.fillPath()
        canvas.wipe(canvas.paper, 0.95, box)
        brush.addPath(hat)
        brush.fillPath()
        canvas.press(EmakiPigment(0.14, 1.3, 1.45), 1.5, box, grain: 0.15)
    }
}
