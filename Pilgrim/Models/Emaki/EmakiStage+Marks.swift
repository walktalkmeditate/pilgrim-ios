import CoreGraphics
import Foundation

extension SIMD3 where Scalar == Double {
    static let gateRed = EmakiPigment(0.16, 1.22, 1.5)
    static let leafRed = EmakiPigment(0.1, 0.86, 0.98)
    static let blossomPink = EmakiPigment(0.05, 0.44, 0.27)
}

extension EmakiStage {

    func paintGate(x: Double, y: Double, height h: Double, tone: Double, pigment: EmakiPigment = .gateRed) {
        let box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.2, x1: x + h, y1: y + 6), brush = self.brush
        func beam(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ width: Double) {
            brush.setLineWidth(width * h)
            brush.move(to: CGPoint(x + a * h, y + b * h))
            brush.addLine(to: CGPoint(x + c * h, y + d * h))
            brush.strokePath()
        }
        func roof(_ lift: Double, _ width: Double) {
            brush.setLineWidth(width * h)
            strokeCurve(
                from: CGPoint(x - 0.58 * h, y - (1.02 + lift) * h), control: CGPoint(x, y - (0.9 + lift) * h),
                to: CGPoint(x + 0.58 * h, y - (1.02 + lift) * h))
        }
        func body() {
            brush.setAlpha(1)
            brush.setLineCap(.butt)
            beam(-0.36, 0, -0.31, -0.93, 0.07)
            beam(0.36, 0, 0.31, -0.93, 0.07)
            beam(-0.43, -0.7, 0.43, -0.7, 0.055)
            beam(0, -0.7, 0, -0.9, 0.05)
            roof(0, 0.085)
        }
        body()
        canvas.wipe(canvas.paper, 0.97, box)
        body()
        canvas.press(pigment, tone * 1.35, box, grain: 0.22)
        brush.setAlpha(1)
        roof(0.045, 0.034)
        beam(-0.364, 0.004, -0.359, -0.075, 0.082)
        beam(0.364, 0.004, 0.359, -0.075, 0.082)
        canvas.press(.sumi, tone * 1.4, box, grain: 0.2)
        brush.setAlpha(0.5)
        beam(-0.335, 0, -0.288, -0.9, 0.012)
        beam(0.385, 0, 0.334, -0.9, 0.012)
        canvas.press(.sumi, tone * 0.6, box, grain: 0.3)
    }

    // MARK: - Birds

    /// A short talk: a few birds crossing in a loose line.
    func paintBirds(minutes: Double, x: Double, y: Double, scale: Double, _ r: EmakiRandom) {
        let count = Int((EmakiMath.clamp(minutes / 3, 3, 13) + 0.5).rounded(.down)), size = EmakiMath.mix(7, 16, scale)
        brush.setLineCap(.round)
        for index in 0..<count {
            let q = Double(index) - Double(count - 1) / 2
            let bx = x + q * size * 2.3 + (r() - 0.5) * size, by = y + abs(q) * size * 0.75 + (r() - 0.5) * size * 1.2
            let k = size * (0.6 + r() * 0.5), up = 0.25 + r() * 0.5
            for side in [-1.0, 1.0] {
                brush.setAlpha(0.95)
                brush.setLineWidth(k * 0.13)
                strokeCurve(
                    from: CGPoint(bx, by), control: CGPoint(bx + side * k * 0.45, by - k * up),
                    to: CGPoint(bx + side * k, by - k * 0.08))
            }
        }
        canvas.press(
            .sumi, 0.9 + scale * 0.5,
            EmakiCanvas.Box(x0: x - size * 40, y0: y - size * 4, x1: x + size * 40, y1: y + size * 14))
    }

    /// A long talk: a whole flock turning together, about three birds a minute.
    func paintMurmur(minutes: Double, x: Double, y: Double, scale: Double, _ r: EmakiRandom) {
        let count = min(260, Int(minutes * 3.2)), size = EmakiMath.mix(90, 170, scale), tilt = (r() - 0.5) * 0.7
        let c = cos(tilt), s = sin(tilt)
        brush.setLineCap(.round)
        for _ in 0..<count {
            let a = r() * 6.283, q = pow(r(), 0.62)
            let wobble = 1 + 0.45 * sin(a * 2 + minutes) + 0.25 * sin(a * 3)
            let fx = cos(a) * q * size * wobble * 1.25
            let fy = sin(a) * q * size * 0.4 * wobble + sin(fx / size * 2.4) * size * 0.22
            let bx = x + fx * c - fy * s, by = y + fx * s + fy * c
            let k = EmakiMath.mix(2.2, 5, scale) * (0.6 + r() * 0.7)
            for side in [-1.0, 1.0] {
                brush.setAlpha(0.55 + r() * 0.4)
                brush.setLineWidth(k * 0.26)
                strokeCurve(
                    from: CGPoint(bx, by), control: CGPoint(bx + side * k * 0.5, by - k * 0.6),
                    to: CGPoint(bx + side * k, by - k * 0.05))
            }
        }
        canvas.press(
            .sumi, 1.15, EmakiCanvas.Box(x0: x - size * 2.6, y0: y - size * 2, x1: x + size * 2.6, y1: y + size * 2))
    }

    // MARK: - Gold, light and mist

    /// Gold leaf drifting in from one edge of the page. `side` is 1 for the right edge, -1 for the left.
    func paintGold(at y: Double, side: Double) {
        let edge: Double = side > 0 ? EmakiCanvas.w : 0
        let bars = [(0.27, -36.0, 9.0, 0.0), (0.52, -6, 12, 0), (0.12, -6, 7, 0.58), (0.36, 26, 9, 0)].map { length, drop, radius, inset in
            (x: edge - side * EmakiCanvas.w * (inset + length / 2) + side * (inset > 0 ? 0 : 20), y: y + drop,
             half: EmakiCanvas.w * length / 2, radius: radius)
        }
        let canvas = self.canvas, noise = EmakiNoise.shared
        canvas.rows(EmakiMath.span(y - 100, (y + 120).rounded(.down), limit: EmakiCanvas.height)) { row in
            let py = Double(row)
            for column in 0..<EmakiCanvas.width {
                let px = Double(column)
                var distance = 1e9
                for bar in bars {
                    let dx = max(0, abs(px - bar.x) - bar.half), dy = py - bar.y
                    let q = (dx * dx + dy * dy).squareRoot() - bar.radius
                    let blend = EmakiMath.clamp(0.5 + 0.5 * (distance - q) / 9)
                    distance = EmakiMath.mix(distance, q, blend) - 9 * blend * (1 - blend) * 0.8
                }
                let rough = distance + (noise(px * 0.2, py * 0.2) - 0.5) * 2
                let leaf = (1 - EmakiMath.smoothstep(-1, 1, rough)) * 0.94
                let isDust = distance > 0 && distance < 46 && noise(px * 0.55, py * 0.55) > 0.885 + distance * 0.002
                let amount = max(leaf, isDust ? 0.75 : 0)
                if amount <= 0 { continue }
                let sheet = noise.cell((column + 13) / 64 * 37 + (row + 20) / 64 * 91)
                let seam = min((column + 13) % 64, (row + 20) % 64) <= 1 ? 0.07 : 0
                let cloud = (noise.fractal(px * 0.02, py * 0.05, 3) - 0.5) * 0.22, grain = (noise(px * 0.8, py * 0.8) - 0.5) * 0.07
                let shade = 0.86 + sheet * 0.13 + cloud + grain + seam
                canvas.lift(row * EmakiCanvas.width + column, amount, EmakiPigment(0.86, 0.67, 0.33) * shade)
            }
        }
        for bar in bars {
            let left = bar.x - bar.half, right = bar.x + bar.half
            canvas.claim(EmakiCanvas.Box(x0: left, y0: bar.y - bar.radius, x1: right, y1: bar.y + bar.radius)) { _, _ in true }
        }
    }

    func paintLantern(x: Double, y: Double, radius: Double) {
        let canvas = self.canvas, columns = EmakiMath.span(x - radius * 3, x + radius * 3, limit: EmakiCanvas.width)
        canvas.rows(EmakiMath.span(y - radius * 3, y + radius * 3, limit: EmakiCanvas.height)) { row in
            for column in columns {
                let dx = (Double(column) - x) / radius, dy = (Double(row) - y) / radius, squared = dx * dx + dy * dy
                let index = row * EmakiCanvas.width + column
                canvas.lift(index, 0.75 * exp(-squared * 1.4), EmakiPigment(1, 0.9, 0.66))
                canvas.ink(index, 0.55 * exp(-squared * 0.9), .ochre)
                canvas.ink(index, 0.28 * exp(-squared * 5), .rust)
            }
        }
        canvas.paintDot(x: x, y: y, radius: max(1, radius * 0.1), amount: 0.95, color: EmakiPigment(1, 0.97, 0.84))
        canvas.claim(EmakiCanvas.Box(x0: x - radius, y0: y - radius, x1: x + radius, y1: y + radius)) { _, _ in true }
    }

    func paintHaze(seed: Double, y: Double, _ r: EmakiRandom) {
        let middle = y - EmakiCanvas.h * EmakiMath.mix(0.03, 0.1, r()), center = r() * EmakiCanvas.w
        let canvas = self.canvas, noise = EmakiNoise.shared, paper = canvas.paper
        canvas.rows(EmakiMath.span(middle - 60, middle + 60, limit: EmakiCanvas.height)) { row in
            for column in 0..<EmakiCanvas.width {
                let drift = noise.fractal(Double(column) * 0.006 + seed, Double(row) * 0.02, 3) - 0.5
                let q = (Double(row) - middle) / 26 + drift * 2, reach = (Double(column) - center) / (EmakiCanvas.w * 0.42)
                canvas.lift(row * EmakiCanvas.width + column, 0.62 * exp(-reach * reach) * exp(-q * q), paper)
            }
        }
    }

    // MARK: - Small things on the ground

    /// Photographs come up as wildflowers, in their own color.
    func paintFlowers(_ photo: [[Double]], at place: CGPoint, scale s: Double, share: Double, _ r: EmakiRandom) {
        let x = place.x, y = place.y
        guard let first = photo.first else { return }
        let main = Self.softened(first), heart = photo.count > 1 ? Self.softened(photo[1]) : nil
        let count = Int(max(7, 26 / share.squareRoot()))
        let box = EmakiCanvas.Box(x0: x - 110 * s, y0: y - 80 * s, x1: x + 110 * s, y1: y + 40 * s)
        var heads: [CGPoint] = []
        for _ in 0..<count {
            let fx = x + (r() + r() - 1) * 62 * s, fy = y + (r() + r() - 1) * 13 * s + 12 * s
            let h = (10 + r() * 22) * s, bend = (r() - 0.5) * h * 0.5
            heads.append(CGPoint(fx + bend, fy - h))
            brush.setAlpha(0.5)
            brush.setLineWidth(0.7 * s)
            brush.setLineCap(.round)
            strokeCurve(from: CGPoint(fx, fy), control: CGPoint(fx, fy - h * 0.6), to: CGPoint(fx + bend, fy - h))
        }
        canvas.press(ground.leaf, 1.1, box)
        for (index, head) in heads.enumerated() where heart == nil || index % 4 != 0 {
            for petal in 0..<5 {
                let a = Double(petal) * 1.257 + Double(index)
                brush.setAlpha(0.62)
                ellipse(head.x + cos(a) * 1.9 * s, head.y + sin(a) * 1.5 * s, 1.9 * s, 1.4 * s, turn: a)
            }
        }
        canvas.press(main, 1.75, box, grain: 0.3)
        guard let heart else { return }
        for (index, head) in heads.enumerated() where index % 4 == 0 {
            brush.setAlpha(0.8)
            ellipse(head.x, head.y, 2.6 * s, 2.1 * s)
        }
        canvas.press(heart, 1.6, box, grain: 0.3)
    }

    private static func softened(_ rgb: [Double]) -> EmakiPigment {
        EmakiInk.matching(red: rgb[0], green: rgb[1], blue: rgb[2]) * 0.72
    }

    /// Standing stones: one for each waypoint, up to seven, smaller toward the edges.
    func paintStones(_ count: Int, x: Double, y: Double, scale s: Double, _ stream: EmakiRandom? = nil) {
        let r = stream ?? chance(5), shown = min(7, count)
        let box = EmakiCanvas.Box(x0: x - 200 * s, y0: y - 80 * s, x1: x + 200 * s, y1: y + 20 * s)
        let stones = (0..<shown).map { index -> CGPath in
            let o = Double(index) - Double(shown - 1) / 2
            let h = (30 - abs(o) * 4 + r() * 12) * s, w = h * (0.34 + r() * 0.16)
            let px = x + o * 25 * s + (r() - 0.5) * 8 * s, py = y + (r() - 0.5) * 6 * s, lean = (r() - 0.5) * 0.22 * h
            let path = CGMutablePath()
            path.move(to: CGPoint(px - w * 0.5, py))
            path.addQuadCurve(to: CGPoint(px - w * 0.1 + lean, py - h), control: CGPoint(px - w * 0.62 + lean, py - h * 0.7))
            path.addQuadCurve(to: CGPoint(px + w * 0.52, py), control: CGPoint(px + w * 0.5 + lean, py - h * 0.95))
            path.closeSubpath()
            return path
        }
        brush.setAlpha(1)
        for stone in stones {
            brush.addPath(stone)
            brush.fillPath()
        }
        canvas.wipe(canvas.paper, 0.9, box)
        for stone in stones {
            brush.setAlpha(0.5)
            brush.addPath(stone)
            brush.fillPath()
            brush.setAlpha(1)
            brush.setLineWidth(1.4 * s)
            brush.addPath(stone)
            brush.strokePath()
        }
        canvas.press(.slate.blended(.sumi, 0.4), 1.05, box)
    }

    /// A stream of chance of its own, so a mark can come or go without moving anything else.
    func chance(_ stream: Int) -> EmakiRandom { EmakiRandom(month.id * 31 + stream) }
}
