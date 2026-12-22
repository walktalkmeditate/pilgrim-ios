import CoreGraphics
import Foundation

/// Snowfield: snowy walks. White ground under a dark sky.
extension EmakiPainter {
    private static let white = EmakiPigment(0.975, 0.978, 0.972)

    static func snow(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.46, skyDensity: 1.5, glow: 0.35, stars: 0, gray: 0.7, skyReach: 0.95, moonY: 0.17, moonRadius: 0.074,
            paleMoon: true)) else { return nil }
        let r = stage.r, noise = EmakiNoise.shared, width = EmakiCanvas.w, height = EmakiCanvas.h
        let facing: Double = stage.isLeft ? 1 : -1
        stage.wash(.slate) { x, y in 0.3 * (0.8 + 0.4 * noise.fractal(x * 0.004, y * 0.01, 3)) }
        let far = stage.chance(23)
        for index in month.released.indices {
            let place = (Double(index) * 0.618 + 0.2).truncatingRemainder(dividingBy: 1)
            let ridge = EmakiRidge(
                x: place * width, width: width * 0.3, height: height * (0.06 + 0.06 * far()), base: height * 0.475,
                seed: Double(index) * 4.1 + 1, tone: 0.62, pigment: .slate, foot: .slate, snow: 1.1, sharp: 1.2)
            stage.owned(by: [.released(index)]) { stage.canvas.paintRidge(ridge) }
        }
        for index in 0..<5 { paintDriftedField(index, on: stage) }
        stage.paintAir(horizon: 0.465)
        stage.place(EmakiSpots(
            gate: .init(stage.across(-0.28), 0.64, 92),
            grove: .init(stage.across(-0.36), 0.585, 0.8),
            red: .init(stage.across(-0.33), 0.845, 0.155),
            bloom: .init(stage.across(0.33), 0.775, 0.13),
            stones: .init(stage.across(0.2), 0.905, 1),
            birds: .init(stage.across(-0.1), 0.3, 0.2),
            gold: (0.415, -facing)))
        if let walk = month.walks.first { stage.owned(by: walk) { paintFootprints(of: walk, facing: facing, on: stage) } }
        for _ in 0..<900 {
            let x = r() * width, y = r() * height * 0.97, radius = 0.6 + pow(r(), 5) * 6
            stage.canvas.paintDot(x: x, y: y, radius: radius, amount: 0.55 + r() * 0.4, color: EmakiPigment(0.99, 0.99, 0.985))
        }
        return stage
    }

    /// One fold of the snow, with the pines that stand on its edge.
    private static func paintDriftedField(_ index: Int, on stage: EmakiStage) {
        let r = stage.r, noise = EmakiNoise.shared, canvas = stage.canvas, isLeft = stage.isLeft, layer = Double(index)
        let q = layer / 4, level = EmakiCanvas.h * EmakiMath.mix(0.475, 0.86, pow(q, 1.15))
        let swell = EmakiCanvas.h * EmakiMath.mix(0.012, 0.045, q), phase = r() * 9
        func edge(_ x: Double) -> Double {
            let drift = (noise.fractal(x * 0.004 + phase, layer, 3) - 0.5) * swell * 2
            return level + sin(x / EmakiCanvas.w * 4.2 + phase) * swell + drift
        }
        let edges = (0..<EmakiCanvas.width).map { edge(Double($0)) }
        let slopes = (0..<EmakiCanvas.width).map { (edge(Double($0) + 70) - edge(Double($0) - 70)) / 140 * (isLeft ? 1.6 : -1.6) }
        let shade = EmakiPigment.indigo.blended(.slate, 0.4)
        canvas.rows(max(0, Int(edges.min() ?? 0))..<EmakiCanvas.height) { row in
            let y = Double(row)
            for column in 0..<EmakiCanvas.width where row >= Int(edges[column]) {
                let v = y - edges[column], cover = EmakiMath.smoothstep(-0.5, 1.5, v), index = row * EmakiCanvas.width + column
                canvas.lift(index, cover * 0.97, white)
                let hollow = (0.05 + 0.3 * EmakiMath.clamp(slopes[column] + 0.25)) * exp(-v / (50 + 90 * q))
                let mottle = 0.05 * EmakiMath.smoothstep(0.5, 0.8, noise.fractal(Double(column) * 0.006, y * 0.02, 3))
                canvas.ink(index, cover * (hollow + 0.035 + mottle), shade)
            }
        }
        let rows = [9, 6, 3, 1, 0], trees = rows[index], before = rows.prefix(index).reduce(0, +)
        for tree in 0..<trees {
            let middle = (isLeft ? 0.74 : 0.26) + (Double(tree) / Double(trees) - 0.5) * EmakiMath.mix(1.1, 0.3, q)
            let x = EmakiMath.clamp(middle + (r() - 0.5) * 0.1, 0.05, 0.95) * EmakiCanvas.w
            let h = EmakiCanvas.h * EmakiMath.mix(0.055, 0.25, q) * (0.75 + r() * 0.4)
            // Counted from the nearest, because the farthest can be hidden.
            stage.shared(by: stage.walks(at: 18 - before - tree, of: 10)) {
                paintSnowyPine(x: x, y: edge(x) + 4, height: h, ink: EmakiMath.mix(0.75, 1.35, q), on: stage)
            }
        }
    }

    private static func paintSnowyPine(x: Double, y: Double, height h: Double, ink: Double, on stage: EmakiStage) {
        let r = stage.r, box = EmakiCanvas.Box(x0: x - h, y0: y - h * 1.3, x1: x + h, y1: y + 8)
        stage.canvas.sketchPine(x: x, y: y, height: h, r, lean: (r() - 0.5) * 0.3)
        stage.canvas.press(.sumi.blended(.indigo, 0.4), ink, box)
        for branch in 0..<11 {
            let z = 0.36 + 0.62 * Double(branch) / 10, spread = h * 0.22 * (1.12 - z * 0.85)
            for _ in 0..<5 {
                stage.brush.setAlpha(0.9)
                let px = x + (r() * 2 - 1) * spread * 1.1, py = y - z * h - h * 0.018 + (r() - 0.5) * h * 0.02
                let rx = spread * (0.16 + r() * 0.2), ry = h * 0.01 * (0.7 + r())
                stage.ellipse(px, py, rx, ry, turn: (r() - 0.5) * 0.3)
            }
        }
        stage.canvas.wipe(white, 0.95, box)
    }

    /// The walk is a line of footprints, with the walker at its far end.
    private static func paintFootprints(of walk: EmakiMonth.Walk, facing: Double, on stage: EmakiStage) {
        let shape = EmakiRiverShape(startX: stage.isLeft ? 0.4 : 0.6, endX: stage.isLeft ? 0.56 : 0.44, sway: 0.2, power: 1.4)
        let path = stage.riverPoints(walk, far: EmakiCanvas.h * 0.6, near: EmakiCanvas.h * 0.985, shape)
        var index = 8, side = 1.0
        while index < min(158, path.count) {
            let step = path[index], scale = EmakiMath.mix(0.18, 1, Double(index) / 160)
            if index >= 14, step.y <= EmakiCanvas.h * 0.955 {
                stage.brush.setAlpha(0.8)
                stage.ellipse(step.x + side * 9 * scale, step.y, 8 * scale, 4.4 * scale)
            }
            index += Int(max(2, 7 - Double(index) / 26))
            side = -side
        }
        stage.canvas.press(.indigo.blended(.slate, 0.5), 0.62)
        // A walk too short to draw leaves no footprints, only the walker.
        let here = path.count > 13 ? path[13] : EmakiRiverPoint(x: shape.startX * EmakiCanvas.w, y: EmakiCanvas.h * 0.61, halfWidth: 0)
        stage.paintPilgrim(x: here.x, y: here.y + 2, height: 44, facing: facing)
    }
}
