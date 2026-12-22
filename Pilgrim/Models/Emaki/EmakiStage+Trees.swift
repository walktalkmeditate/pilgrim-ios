import CoreGraphics
import Foundation

extension EmakiCanvas {
    func line(_ a: CGPoint, _ b: CGPoint, width: Double, alpha: Double) {
        brush.setAlpha(alpha)
        brush.setLineWidth(width)
        brush.move(to: a)
        brush.addLine(to: b)
        brush.strokePath()
    }

    /// Draws on the scratch sheet; the caller presses it.
    func sketchPine(x: Double, y: Double, height h: Double, _ r: EmakiRandom, lean: Double) {
        brush.setLineCap(.round)
        var spine: [CGPoint] = [], px = x
        for step in 0...10 {
            let q = Double(step) / 10
            px += (sin(q * 4 + lean * 20) * 0.035 + lean * 0.1) * h * 0.5
            spine.append(CGPoint(x: px, y: y - q * h))
        }
        for step in 0..<10 {
            let alpha = 0.55 + r() * 0.3
            line(spine[step], spine[step + 1], width: max(0.6, h * 0.021 * (1 - Double(step) / 13)), alpha: alpha)
        }
        let clusters = 9 + Int(h / 16)
        for cluster in 0..<clusters {
            let q = 0.34 + 0.66 * pow(Double(cluster) / Double(clusters - 1), 0.85)
            let stem = spine[min(10, Int(q * 10))], spread = h * 0.24 * (1.12 - q * 0.82)
            let side: Double = cluster % 2 == 0 ? -1 : 1
            let bx = stem.x + side * spread * (0.25 + r() * 0.75)
            let by = y - q * h + spread * 0.12 * (r() - 0.3)
            brush.setAlpha(0.4)
            brush.setLineWidth(max(0.4, h * 0.006))
            brush.move(to: CGPoint(x: stem.x, y: y - q * h + h * 0.02))
            brush.addQuadCurve(to: CGPoint(x: bx, y: by), control: CGPoint(x: (stem.x + bx) / 2, y: by + h * 0.02))
            brush.strokePath()
            let needles = Int(26 + h * 0.24), dark = 0.22 + r() * 0.5
            for _ in 0..<needles {
                let ox = (r() + r() - 1) * spread * 0.78
                let oy = (r() + r() - 1) * h * 0.035 - abs(ox) * 0.05
                let angle = -1.57 + ox / spread + (r() - 0.5) * 0.7
                let length = h * (0.028 + r() * 0.045)
                let alpha = dark * (0.35 + r() * 0.65)
                let width = max(0.35, h * 0.0042 * (0.6 + r()))
                let from = CGPoint(x: bx + ox, y: by + oy)
                line(from, CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length), width: width, alpha: alpha)
            }
        }
    }
}

extension EmakiStage {
    /// Draws on the scratch sheet and collects the twig ends, where blossom goes; the caller presses it.
    func sketchTrunk(
        from start: CGPoint, height h: Double, _ r: EmakiRandom, tips: inout [CGPoint], angle: Double? = nil, depth: Int = 0
    ) {
        let a = angle ?? -1.57 + (r() - 0.5) * 0.35
        if depth > 6 {
            tips.append(start)
            return
        }
        let length = h * (depth > 0 ? 0.24 : 0.27) * pow(0.8, Double(depth)) * (0.75 + r() * 0.5)
        let end = CGPoint(start.x + cos(a) * length, start.y + sin(a) * length)
        brush.setAlpha(0.85)
        brush.setLineCap(.round)
        brush.setLineWidth(max(0.5, h * 0.058 * pow(0.64, Double(depth))))
        let bendX = (r() - 0.5) * length * 0.5, bendY = (r() - 0.5) * length * 0.2
        strokeCurve(from: start, control: CGPoint((start.x + end.x) / 2 + bendX, (start.y + end.y) / 2 + bendY), to: end)
        if depth > 1 { tips.append(end) }
        let count = depth < 1 ? 3 : (r() < 0.25 ? 3 : 2), twist = (r() - 0.5) * 0.5
        for index in 0..<count {
            let fan = (Double(index) - Double(count - 1) / 2) * (0.5 + r() * 0.62)
            let next = (a + fan + twist) * 0.86 - 1.57 * 0.14
            sketchTrunk(from: end, height: h, r, tips: &tips, angle: next, depth: depth + 1)
        }
    }

    /// A small tree in flower, or in red leaf, with petals on the ground.
    func paintBlossom(x: Double, y: Double, height h: Double, _ r: EmakiRandom, tone: Double, pigment: EmakiPigment) {
        paintVeil(x: x, y: y - h * 0.62, radiusX: h * 0.55, radiusY: h * 0.42, amount: 0.85)
        var tips: [CGPoint] = []
        sketchTrunk(from: CGPoint(x, y), height: h, r, tips: &tips)
        let box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.5, x1: x + h, y1: y + 6)
        canvas.press(.sumi, tone * 1.25, box)
        let passes: [(count: Int, size: Double, spread: Double, alpha: Double, strength: Double)] = [
            (1, 0.06, 0.1, 0.05, 0.75), (2, 0.02, 0.09, 0.16, 0.8), (3, 0.0085, 0.13, 0.55, 0.95)
        ]
        for pass in passes {
            for tip in tips {
                for _ in 0..<pass.count {
                    let radius = h * pass.size * (0.45 + r() * 0.9), spread = h * pass.spread
                    brush.setAlpha(pass.alpha)
                    let px = tip.x + (r() + r() - 1) * spread, py = tip.y + (r() + r() - 1) * spread
                    ellipse(px, py, radius, radius * 0.8, turn: r() * 3)
                }
            }
            canvas.press(pigment, pass.strength, box, grain: 0.35)
        }
        for _ in 0..<26 {
            let radius = h * 0.008 * (0.6 + r())
            brush.setAlpha(0.6)
            let px = x + (r() + r() - 1) * h * 0.9, py = y + r() * h * 0.07 - h * 0.01
            ellipse(px, py, radius * 1.3, radius * 0.7)
        }
        canvas.press(pigment, 0.8, box, grain: 0.3)
    }

    /// Clears a soft patch of paper so what stands in front can be read.
    func paintVeil(x: Double, y: Double, radiusX: Double, radiusY: Double, amount: Double) {
        let canvas = self.canvas, noise = EmakiNoise.shared, paper = canvas.paper
        let columns = EmakiMath.span(x - radiusX * 2, x + radiusX * 2, limit: EmakiCanvas.width)
        canvas.rows(EmakiMath.span(y - radiusY * 2, y + radiusY * 2, limit: EmakiCanvas.height)) { row in
            for column in columns {
                let dx = (Double(column) - x) / radiusX, dy = (Double(row) - y) / radiusY
                let cloud = 0.6 + 0.8 * noise(Double(column) * 0.008, Double(row) * 0.02)
                canvas.lift(row * EmakiCanvas.width + column, amount * exp(-(dx * dx + dy * dy) * 1.5) * cloud, paper)
            }
        }
    }
}
