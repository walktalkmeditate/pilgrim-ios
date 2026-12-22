import CoreGraphics
import Foundation

/// Avenue of gates: Honor walks and pilgrimage stages. A gate for each walk, receding into cedars.
extension EmakiPainter {
    static func gates(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.47, skyDensity: 0.7, skyReach: 0.5, moonX: 0.5, moonY: 0.19, moonRadius: 0.072)) else { return nil }
        let count = max(3, min(12, month.walks.count)), depth = max(3, min(12, month.seatCount)), facing: Double = stage.isLeft ? 1 : -1
        let avenue = Avenue(facing: facing)
        if !month.released.isEmpty { stage.paintReleasedRange(base: 0.495) }
        stage.paintAir(horizon: 0.49)
        // The avenue is made of gates, so an Honor arrival is not marked again.
        stage.place(EmakiSpots(birds: .init(0.5, 0.315, 0.1), gold: (0.445, facing)))
        for index in stride(from: count - 1, through: 0, by: -1) {
            let q = 1 - Double(index) / Double(depth), here = avenue.at(Double(index))
            // The farthest gates are hidden, so the nearest eight are enough to go around.
            stage.shared(by: stage.walks(at: index, of: min(count, 8))) {
                stage.apart(100 + index) {
                    paintCedars(beside: avenue.at(Double(index) + 0.35), nearness: q, on: stage)
                    paintPaving(avenue, from: index, on: stage)
                }
                stage.paintGate(x: here.x, y: here.y, height: EmakiCanvas.h * 0.485 * here.scale, tone: EmakiMath.mix(0.5, 0.92, q))
            }
            if index > 0 {
                stage.canvas.paintMist(
                    at: here.y - 10, height: EmakiCanvas.h * 0.055 * here.scale + 12, amount: 0.4, seed: Double(index) * 3)
            }
            if index == 1 { paintWalker(on: avenue, stage) }
        }
        return stage
    }

    private struct Avenue {
        let facing: Double

        func at(_ distance: Double) -> (x: Double, y: Double, scale: Double) {
            let scale = 1 / (1 + distance * 0.62)
            let x = EmakiCanvas.w * (0.5 + facing * 0.045 * sin(distance * 0.55))
            return (x, EmakiCanvas.h * 0.5 + EmakiCanvas.h * 0.43 / (1 + distance * 0.62), scale)
        }
    }

    private static func paintWalker(on avenue: Avenue, _ stage: EmakiStage) {
        let here = avenue.at(0.45)
        stage.place(EmakiSpots(
            red: .init(stage.across(0.33), 0.955, 0.15), bloom: .init(stage.across(-0.33), 0.955, 0.15),
            stones: .init(stage.across(0.2), 0.935, 0.95), flowers: .init(stage.across(-0.21), 0.955, 1.1)))
        stage.paintPilgrim(x: here.x + avenue.facing * 34, y: here.y, height: 92, facing: -avenue.facing)
    }

    private static func paintPaving(_ avenue: Avenue, from index: Int, on stage: EmakiStage) {
        let r = stage.r, brush = stage.brush, half = EmakiCanvas.w * 0.19
        let far = avenue.at(Double(index)), near = avenue.at(max(-0.6, Double(index) - 1))
        brush.setAlpha(1)
        brush.addLines(between: [
            CGPoint(far.x - far.scale * half, far.y), CGPoint(far.x + far.scale * half, far.y),
            CGPoint(near.x + near.scale * half, near.y), CGPoint(near.x - near.scale * half, near.y)
        ])
        brush.fillPath()
        stage.canvas.wipe(stage.canvas.paper, 0.75)
        for step in 0..<5 {
            let e = avenue.at(Double(index) - Double(step) / 5), reach = e.scale * EmakiCanvas.w * 0.185
            brush.setAlpha(0.35 + r() * 0.3)
            let left = CGPoint(e.x - reach, e.y + r() * 3), middle = CGPoint(e.x + r() * 20, e.y + 2)
            stage.taper([left, middle, CGPoint(e.x + reach, e.y + r() * 3)], from: 2.6 * e.scale + 0.5, to: 1.4 * e.scale + 0.3)
        }
        stage.canvas.press(.sumi, 0.75)
    }

    // MARK: - Cedars

    private struct Cedar { let x, y, height, girth, ink: Double }

    private static func paintCedars(beside place: (x: Double, y: Double, scale: Double), nearness: Double, on stage: EmakiStage) {
        let r = stage.r
        for side in [-1.0, 1.0] {
            for row in [1.02, 1.55] {
                let x = place.x + side * place.scale * EmakiCanvas.w * row * 0.5
                if x < -160 || x > EmakiCanvas.w + 160 { continue }
                let at = x + (r() - 0.5) * 40 * place.scale, height = EmakiCanvas.h * 1.1 * place.scale * (0.85 + r() * 0.3)
                let cedar = Cedar(
                    x: at, y: place.y + 4, height: height, girth: 86 * place.scale, ink: EmakiMath.mix(0.4, 1.05, nearness))
                let box = EmakiCanvas.Box(x0: at - height * 0.5, y0: 0, x1: at + height * 0.5, y1: cedar.y + cedar.girth)
                paintCedarTrunk(cedar, box: box, on: stage)
                paintCedarCrown(cedar, box: box, on: stage)
            }
        }
    }

    private static func paintCedarTrunk(_ cedar: Cedar, box: EmakiCanvas.Box, on stage: EmakiStage) {
        let r = stage.r, x = cedar.x, y = cedar.y, h = cedar.height, girth = cedar.girth
        func trunk() {
            let line = [CGPoint(x, y), CGPoint(x + girth * 0.05, y - h * 0.5), CGPoint(x, y - h * 0.9)]
            stage.taper(line, from: girth * 0.72, to: 1)
            for index in 0..<5 {
                let side = Double(index - 2)
                let root = stage.curve(
                    CGPoint(x + side * girth * 0.11, y - girth * 0.3), CGPoint(x + side * girth * 0.24, y),
                    CGPoint(x + side * girth * 0.46, y + girth * 0.12))
                stage.taper(root, from: girth * 0.18, to: 1)
            }
        }
        stage.brush.setAlpha(1)
        trunk()
        stage.canvas.wipe(stage.canvas.paper, 0.8, box)
        stage.brush.setAlpha(0.8)
        trunk()
        stage.brush.setAlpha(1)
        for index in 0..<9 {
            let offset = (Double(index) / 8 - 0.5) * girth * 0.6
            let low = CGPoint(x + offset, y - r() * girth), high = CGPoint(x + offset * 0.8 + r() * 3, y - h * 0.4)
            stage.taper([low, high], from: 0.8 + girth * 0.025, to: 0.5)
        }
        stage.canvas.press(.sumi.blended(.rust, 0.42), cedar.ink * 0.85, box, grain: 0.25)
    }

    private static func paintCedarCrown(_ cedar: Cedar, box: EmakiCanvas.Box, on stage: EmakiStage) {
        let brush = stage.brush, tiers = 15, r = stage.r, x = cedar.x, h = cedar.height
        func edge(_ side: Double) -> [CGPoint] {
            (0...tiers).flatMap { tier -> [CGPoint] in
                let c = Double(tier) / Double(tiers), y = cedar.y - h * (1 - c * 0.7)
                let shape = pow(c, 0.72) * (0.82 + r() * 0.36), spread = h * 0.155 * shape * (1 - 0.82 * EmakiMath.smoothstep(0.8, 1, c))
                return [CGPoint(x + side * spread, y + h * 0.03), CGPoint(x + side * spread * 0.62, y + h * 0.034)]
            }
        }
        let left = edge(-1), right = edge(1)
        let crown = CGMutablePath()
        crown.addLines(between: [CGPoint(x, cedar.y - h * 1.01)] + left + right.reversed())
        crown.closeSubpath()
        brush.setAlpha(1)
        brush.addPath(crown)
        brush.fillPath()
        stage.canvas.wipe(stage.canvas.paper, 0.85, box)
        brush.setAlpha(0.62)
        brush.addPath(crown)
        brush.fillPath()
        stage.canvas.press(.matsu.blended(.sumi, 0.3), cedar.ink * 0.85, box, grain: 0.45)
        sketchCedarNeedles(cedar, rows: tiers * 2, on: stage)
        stage.canvas.press(.matsu.blended(.sumi, 0.42), cedar.ink, box, grain: 0.35)
    }

    private static func sketchCedarNeedles(_ cedar: Cedar, rows: Int, on stage: EmakiStage) {
        let r = stage.r, h = cedar.height
        for row in 0..<rows {
            let z = 1 - (Double(row) + r()) / Double(rows) * 0.7, y = cedar.y - h * z
            if y < -40 { continue }
            let u = (1 - z) / 0.7, spread = h * 0.165 * pow(u, 0.72) * (1 - 0.7 * EmakiMath.smoothstep(0.82, 1, u))
            for _ in 0..<13 {
                let o = r() * 2 - 1, x = cedar.x + o * spread, length = h * (0.016 + r() * 0.026), droop = y + abs(o) * spread * 0.22
                stage.brush.setAlpha(0.35 + r() * 0.5)
                let needle = stage.curve(
                    CGPoint(x - o * length, droop), CGPoint(x, droop + length * 0.15), CGPoint(x + o * length, droop + length * 0.75), steps: 3)
                stage.taper(needle, from: max(0.8, h * 0.0052), to: 0.5)
            }
        }
    }
}
