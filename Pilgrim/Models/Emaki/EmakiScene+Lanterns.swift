import CoreGraphics
import Foundation

/// Night of lanterns: each walk after dark sets a paper lantern on the water.
extension EmakiPainter {
    static func lanterns(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.56, skyDensity: 0.92, glow: 0.8, skyReach: 0.92, glowHeight: 0.5, moonY: 0.13, moonRadius: 0.056)) else { return nil }
        let canvas = stage.canvas, facing: Double = stage.isLeft ? 1 : -1
        // At night mist and water lift toward moonlight instead of paper.
        canvas.paper = EmakiPigment(0.4, 0.5, 0.68)
        stage.paintReleasedRange(base: 0.545)
        paintNightWater(stage)
        stage.place(EmakiSpots(
            gate: .init(stage.across(-0.27), 0.668, 92, tone: 1),
            birds: .init(stage.across(-0.02), 0.33, 0.2),
            gold: (0.535, -facing)))
        for (walk, lantern) in zip(month.walks, float(month.walks.count, stage.r)) {
            stage.owned(by: walk) { stage.paintPaperLantern(x: lantern.x, y: lantern.y, radius: lantern.radius) }
        }

        let shore = stage.isLeft ? 0.8 : 0.2
        canvas.paintRidge(EmakiRidge(
            x: shore * EmakiCanvas.w, width: EmakiCanvas.w * 0.34, height: 34, base: EmakiCanvas.h * 0.99, seed: 3, tone: 1.5,
            pigment: .sumi, foot: .sumi, sharp: 0.1, mist: 0.3))
        canvas.paper = EmakiPigment(0.62, 0.68, 0.8)
        stage.place(EmakiSpots(
            grove: .init(shore + facing * 0.14, 0.975, 0.8),
            red: .init(shore + facing * 0.13, 0.975, 0.115),
            bloom: .init(shore + facing * 0.13, 0.975, 0.115),
            stones: .init(shore - facing * 0.12, 0.985, 0.9),
            flowers: .init(shore + facing * 0.06, 0.985, 1.1)))
        canvas.paper = EmakiPigment(0.945, 0.942, 0.92)
        stage.paintPilgrim(x: shore * EmakiCanvas.w, y: EmakiCanvas.h * 0.972, height: 74, facing: -facing)
        return stage
    }

    private static func paintNightWater(_ stage: EmakiStage) {
        let canvas = stage.canvas, noise = EmakiNoise.shared, width = EmakiCanvas.w, height = EmakiCanvas.h
        let seed = Double(stage.month.id)
        canvas.paintRidge(EmakiRidge(
            x: width * (stage.isLeft ? 0.92 : 0.08), width: width * 0.62, height: height * 0.17, base: height * 0.6, seed: seed,
            tone: 1.1, pigment: .indigo, foot: .indigo, sharp: 0.6, mist: 0.7))
        canvas.paintRidge(EmakiRidge(
            x: width * (stage.isLeft ? 0.1 : 0.9), width: width * 0.46, height: height * 0.09, base: height * 0.605, seed: seed + 5,
            tone: 1.2, pigment: .indigo, foot: .indigo, sharp: 0.4, mist: 0.7))
        let shore = height * 0.606
        canvas.rows(Int(shore)..<EmakiCanvas.height) { row in
            for column in 0..<EmakiCanvas.width {
                let index = row * EmakiCanvas.width + column, below = Double(index) / width - shore
                if below >= 0 { canvas.lift(index, EmakiMath.smoothstep(0, 10, below), EmakiPigment(0.8, 0.84, 0.88)) }
            }
        }
        stage.wash(.indigo) { x, y in
            if y < shore { return 0 }
            let below = y - shore, streak = 0.88 + 0.24 * noise(x * 0.006, y * 0.07)
            let deep = (0.85 + 0.55 * below / (height - shore)) * streak * EmakiMath.smoothstep(0, 14, below)
            let ripple = EmakiMath.smoothstep(0.6, 0.78, noise.fractal(x * 0.005, y * 0.15, 3)) * 0.22
            return deep + ripple * EmakiMath.smoothstep(0, 60, below)
        }
    }

    /// Lanterns drift out in a loose spiral, nearer ones larger.
    private static func float(_ count: Int, _ r: EmakiRandom) -> [(x: Double, y: Double, radius: Double)] {
        (0..<count).map { index in
            let near = pow((Double(index) + 0.5) / Double(count), 1.25)
            let spread = EmakiMath.mix(0.4, 0.34, near) * (0.35 + 0.65 * r()).squareRoot()
            let x = EmakiMath.clamp(0.5 + cos(Double(index) * 2.399) * spread, 0.07, 0.93) * EmakiCanvas.w
            return (x, EmakiMath.mix(EmakiCanvas.h * 0.632, EmakiCanvas.h * 0.93, near), EmakiMath.mix(7, 34, near))
        }
    }
}

extension EmakiStage {
    /// A lit paper lantern on the water, over its broken reflection.
    fileprivate func paintPaperLantern(x: Double, y: Double, radius: Double) {
        let canvas = self.canvas
        for step in 0..<9 {
            let k = Double(step), top = y + radius * (1.5 + k * 1.05), amount = 0.62 * pow(1 - k / 9, 1.3)
            let half = radius * (0.8 + r() * 0.8) * (1 + k * 0.1), tall = radius * 0.42
            let columns = EmakiMath.span(x - half, x + half, limit: EmakiCanvas.width)
            for row in EmakiMath.span(top, top + tall, limit: EmakiCanvas.height) {
                let swell = sin(.pi * EmakiMath.clamp((Double(row) - top) / tall))
                for column in columns {
                    let soft = 1 - EmakiMath.smoothstep(0.5, 1, abs(Double(column) - x) / half)
                    canvas.lift(row * EmakiCanvas.width + column, amount * soft * swell, EmakiPigment(1, 0.76, 0.4))
                }
            }
        }
        paintLantern(x: x, y: y, radius: radius * 2.1)
        let box = EmakiCanvas.Box(x0: x - radius * 2, y0: y - radius * 2, x1: x + radius * 2, y1: y + radius * 2)
        func fill(_ dx: Double, _ dy: Double, _ width: Double, _ height: Double) {
            brush.fill(CGRect(x: x + dx * radius, y: y + dy * radius, width: width * radius, height: height * radius))
        }
        brush.setAlpha(1)
        let body = CGRect(x: x - radius * 0.52, y: y - radius * 0.78, width: radius * 1.04, height: radius * 1.5)
        brush.addPath(CGPath(roundedRect: body, cornerWidth: radius * 0.16, cornerHeight: radius * 0.16, transform: nil))
        brush.fillPath()
        canvas.wipe(EmakiPigment(1, 0.87, 0.58), 0.96, box)
        brush.setAlpha(1)
        fill(-0.58, -0.86, 1.16, 0.1)
        fill(-0.66, 0.72, 1.32, 0.13)
        brush.setAlpha(0.35)
        fill(-0.02, -0.78, 0.05, 1.5)
        canvas.press(.sumi, 1.4, box)
    }
}
