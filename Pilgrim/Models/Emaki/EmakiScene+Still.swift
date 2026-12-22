import CoreGraphics
import Foundation

/// Still water: much meditation. A low horizon and its reflection.
extension EmakiPainter {
    static func still(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.5, glow: 0.62, skyReach: 0.46, glowHeight: 0.4, moonY: 0.235, moonRadius: 0.105)) else { return nil }
        let facing: Double = stage.isLeft ? 1 : -1
        stage.paintReleasedRange(base: 0.485)
        stage.shared(by: month.walks) { paintFarShore(stage) }
        stage.paintAir(horizon: 0.485)
        stage.place(EmakiSpots(
            gate: .init(stage.across(-0.12), 0.505, 74),
            grove: .init(stage.across(0.4), 0.497, 0.7),
            red: .init(stage.across(0.02), 0.5, 0.085),
            bloom: .init(stage.across(0.1), 0.5, 0.075),
            birds: .init(stage.across(-0.05), 0.345, 0.2),
            gold: (0.418, -facing)))
        reflect(stage)
        stage.shared(by: month.walks) { paintNearShore(stage) }
        stage.place(EmakiSpots(stones: .init(stage.across(0.27), 0.902, 0.9), flowers: .init(stage.across(0.2), 0.905, 1)))
        stage.paintPilgrim(
            x: EmakiCanvas.w * (stage.isLeft ? 0.66 : 0.34), y: EmakiCanvas.h * 0.893, height: 64, facing: -facing)
        return stage
    }

    private static func paintFarShore(_ stage: EmakiStage) {
        let r = stage.r, x = stage.isLeft ? 0.8 : 0.2, inward: Double = stage.isLeft ? -1 : 1
        stage.canvas.paintRidge(EmakiRidge(
            x: x * EmakiCanvas.w, width: EmakiCanvas.w * 0.4, height: EmakiCanvas.h * 0.028, base: EmakiCanvas.h * 0.505,
            seed: 4, tone: 0.85, pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.1, mist: 0.6))
        for index in 0..<4 {
            let place = Double(index), height = EmakiCanvas.h * (0.115 - 0.017 * place + r() * 0.02), tilt = (r() - 0.5) * 0.5
            stage.canvas.sketchPine(
                x: EmakiCanvas.w * (x + (place - 1.5) * 0.07 * inward), y: EmakiCanvas.h * 0.493, height: height, r, lean: tilt)
        }
        stage.canvas.press(stage.ground.land, 1.15)
    }

    /// Everything above the shoreline again, upside down. The longer you sat, the clearer it holds.
    private static func reflect(_ stage: EmakiStage) {
        let canvas = stage.canvas, noise = EmakiNoise.shared, paper = canvas.paper, water = stage.ground.water
        let width = EmakiCanvas.width, shore = Int(EmakiCanvas.h * 0.507), depth = EmakiCanvas.h - Double(shore)
        let sat = EmakiMath.clamp(stage.month.walks.map(\.sitMinutes).reduce(0, +) / 120)
        let above = EmakiField(copying: canvas.pixels, count: (shore + 1) * width * 3)
        canvas.rows(shore..<EmakiCanvas.height) { row in
            let y = Double(row), d = y - Double(shore), q = d / depth
            let restless = (2 + 60 * q) * EmakiMath.mix(1.6, 0.55, sat), clarity = EmakiMath.mix(0.88, 0.42, q)
            for column in 0..<width {
                let x = Double(column), ripple = (noise.fractal(x * 0.01, y * 0.22, 2) - 0.5) * restless
                let wave = (noise(x * 0.015, y * 0.6) - 0.5) * (2 + 14 * q)
                let fromRow = max(0, min(shore - 1, Int(Double(shore) - 1 - d * 0.985 + wave)))
                let from = (fromRow * width + max(0, min(width - 1, Int(x + ripple)))) * 3, index = row * width + column
                for channel in 0..<3 {
                    canvas.pixels[index * 3 + channel] = Float(EmakiMath.mix(paper[channel], Double(above.values[from + channel]), clarity))
                }
                let streak = EmakiMath.smoothstep(0.64, 0.8, noise.fractal(x * 0.004, y * 0.2, 3)) * 0.15
                canvas.ink(index, 0.07 + 0.1 * q + streak * EmakiMath.smoothstep(0.02, 0.3, q), water)
            }
        }
        stage.reflectionY = Double(shore) + (Double(shore) - stage.moon.y * EmakiCanvas.h) / 0.985
        canvas.paintMist(at: Double(shore) + 1, height: 9, amount: 0.55, seed: 2)
    }

    private static func paintNearShore(_ stage: EmakiStage) {
        stage.veiled(EmakiPigment(0.8, 0.84, 0.87)) {
            for index in 0..<3 {
                let place = Double(index), middle: Double = index == 1 ? 1 : 0
                stage.canvas.paintRidge(EmakiRidge(
                    x: EmakiCanvas.w * ((stage.isLeft ? 0.2 : 0.8) + (place - 1) * 0.055), width: 34 + 16 * middle,
                    height: 20 + 18 * middle, base: EmakiCanvas.h * (0.815 + 0.012 * place),
                    seed: place * 3 + Double(stage.month.walks.count), tone: 1.05,
                    pigment: stage.ground.land, foot: stage.ground.land, sharp: 0.2, mist: 0.35))
            }
            stage.canvas.paintRidge(EmakiRidge(
                x: EmakiCanvas.w * (stage.isLeft ? 0.74 : 0.26), width: EmakiCanvas.w * 0.3, height: 22, base: EmakiCanvas.h * 0.905,
                seed: 8, tone: 0.95, pigment: stage.ground.land, foot: stage.ground.foot, rough: 2, sharp: 0.1, mist: 0.5))
        }
    }
}
