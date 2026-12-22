import CoreGraphics
import Foundation

/// Bridge in rain: rainy walks. Slanting rain and a small bridge.
extension EmakiPainter {
    static func rain(_ month: EmakiMonth) -> EmakiStage? {
        let water = EmakiPigment.indigo.blended(.slate, 0.3)
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.44, skyDensity: 1.25, glow: 0.35, gray: 0.75, skyReach: 0.36, moonY: 0.16, moonRadius: 0.052,
            land: .indigo.blended(.sumi, 0.35), foot: .slate, water: water)) else { return nil }
        let facing: Double = stage.isLeft ? 1 : -1
        paintRainyDistance(stage)
        // Rain is already the subject here, so the far distance keeps only the other weather.
        stage.paintAir(horizon: 0.45, marks: EmakiMarks(month.walks.filter { $0.condition != .rain }))
        stage.place(EmakiSpots(
            gate: .init(stage.across(0.28), 0.512, 82),
            grove: .init(stage.across(0.1), 0.47, 0.6),
            red: .init(stage.across(-0.16), 0.474, 0.078),
            bloom: .init(stage.across(-0.3), 0.474, 0.07),
            birds: .init(stage.across(0.12), 0.3, 0.2),
            gold: (0.375, facing)))
        stage.shared(by: month.walks) { paintBridge(stage, facing: facing) }
        paintRainyBank(stage)
        paintRainfall(stage, facing: facing)
        return stage
    }

    private static func paintRainyDistance(_ stage: EmakiStage) {
        let r = stage.r, noise = EmakiNoise.shared, width = EmakiCanvas.w, height = EmakiCanvas.h
        stage.wash(.sumi) { x, y in
            let low = y / height + (noise.fractal(x * 0.004, y * 0.012, 3) - 0.5) * 0.16
            return 0.85 * pow(1 - EmakiMath.smoothstep(0, 0.2, low), 1.2)
        }
        stage.paintReleasedRange(base: 0.43)
        for _ in 0..<26 {
            let x = r() * width, tall = height * (0.035 + r() * 0.045)
            stage.canvas.sketchPine(x: x, y: height * 0.462, height: tall, r, lean: 0)
        }
        stage.canvas.press(.slate, 0.62)
        stage.canvas.paintRidge(EmakiRidge(
            x: width * 0.5, width: width * 0.8, height: 14, base: height * 0.47, seed: 2, tone: 0.5,
            pigment: .slate, foot: .slate, sharp: 0.1, mist: 0.5))
        let shore = height * 0.475
        stage.wash(stage.ground.water) { x, y in
            if y < shore { return 0 }
            let below = y - shore, ripple = EmakiMath.smoothstep(0.55, 0.75, noise.fractal(x * 0.006, y * 0.11, 3)) * 0.22
            return EmakiMath.smoothstep(0, 16, below) * (0.34 + 0.3 * below / (height - shore) + ripple)
        }
    }

    private struct Bridge {
        let level, start, end, rise, slope: Double

        func deck(_ x: Double) -> Double {
            let arch = rise * sin(.pi * EmakiMath.clamp((x - start) / (end - start)))
            return level - arch + (x - EmakiCanvas.w / 2) * 0.055 * slope
        }

        func pier(_ index: Int) -> Double { EmakiMath.mix(start, end, (Double(index) + 0.5) / 6) }
    }

    private static func paintBridge(_ stage: EmakiStage, facing: Double) {
        let r = stage.r, brush = stage.brush, canvas = stage.canvas, isLeft = stage.isLeft
        let level = EmakiCanvas.h * (0.68 + r() * 0.06), start = -40 - r() * 260 * (isLeft ? 1 : 0)
        let end = EmakiCanvas.w + 40 + r() * 260 * (isLeft ? 0 : 1), rise = EmakiCanvas.h * (0.075 + r() * 0.065)
        let bridge = Bridge(level: level, start: start, end: end, rise: rise, slope: facing)
        paintPiers(of: bridge, on: stage)

        let steps = Array(stride(from: start, through: end, by: 12))
        func band(_ offset: Double, _ thickness: Double, _ alpha: Double) {
            brush.setAlpha(alpha)
            brush.addLines(between: steps.map { CGPoint($0, bridge.deck($0) + offset) }
                + steps.reversed().map { CGPoint($0, bridge.deck($0) + offset + thickness) })
            brush.fillPath()
        }
        band(-6, 34, 1)
        canvas.wipe(EmakiPigment(0.86, 0.78, 0.66), 0.92)
        band(-6, 34, 0.42)
        canvas.press(.ochre.blended(.rust, 0.45), 0.9)
        band(22, 9, 1)
        band(-6, 4, 1)
        canvas.press(.sumi, 1.3)
        let walker = EmakiCanvas.w * (isLeft ? 0.6 : 0.4)
        stage.paintPilgrim(x: walker, y: bridge.deck(walker) - 2, height: 96, facing: -facing)
        // The rail comes last, so the walker stands behind it.
        band(-44, 7, 1)
        for x in stride(from: start, to: end, by: 74) {
            brush.setAlpha(1)
            brush.fill(CGRect(x: x, y: bridge.deck(x) - 52, width: 8, height: 52))
        }
        canvas.press(.sumi.blended(.rust, 0.3), 1.2)
    }

    private static func paintPiers(of bridge: Bridge, on stage: EmakiStage) {
        let r = stage.r, brush = stage.brush
        func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, width: Double) {
            brush.setLineWidth(width)
            brush.move(to: CGPoint(x0, y0))
            brush.addLine(to: CGPoint(x1, y1))
            brush.strokePath()
        }
        brush.setAlpha(1)
        brush.setLineCap(.butt)
        for index in 0..<6 {
            let x = bridge.pier(index)
            for side in [-1.0, 1.0] { line(x + side * 17, bridge.deck(x), x + side * 25, bridge.level + 108, width: 12) }
            line(x - 34, bridge.level + 20, x + 34, bridge.level + 14, width: 8)
        }
        stage.canvas.press(.sumi.blended(.rust, 0.25), 1.15)
        for index in 0..<6 {
            let x = bridge.pier(index)
            for step in 0..<8 {
                let y = bridge.level + 116 + Double(step) * 15
                brush.setAlpha(0.5 * (1 - Double(step) / 8))
                let left = x - 32 + r() * 10, right = x + 30 - r() * 10
                line(left, y, right, y, width: 6)
            }
        }
        stage.canvas.press(.sumi, 0.7)
    }

    /// A near bank, only when there is something to stand on it.
    private static func paintRainyBank(_ stage: EmakiStage) {
        guard stage.marks.waypoints > 0 || !stage.marks.photos.isEmpty else { return }
        stage.canvas.paintRidge(EmakiRidge(
            x: EmakiCanvas.w * stage.across(-0.36), width: EmakiCanvas.w * 0.3, height: 38, base: EmakiCanvas.h * 0.985, seed: 7,
            tone: 1.1, pigment: stage.ground.land, foot: stage.ground.land, sharp: 0.1, mist: 0.3))
        stage.place(EmakiSpots(stones: .init(stage.across(-0.38), 0.968, 1), flowers: .init(stage.across(-0.27), 0.975, 1.1)))
    }

    private static func paintRainfall(_ stage: EmakiStage, facing: Double) {
        let r = stage.r, brush = stage.brush, heaviness = EmakiMath.clamp(Double(stage.month.walks.count) / 6, 0.4, 1)
        let sheets: [(count: Double, strength: Double, slant: Double, pigment: EmakiPigment)] = [
            (330, 0.62, 0.2, .sumi), (230, 0.5, 0.27, .slate)
        ]
        for sheet in sheets {
            for _ in 0..<Int((sheet.count * heaviness).rounded(.up)) {
                let x = r() * EmakiCanvas.w * 1.3 - EmakiCanvas.w * 0.15, y = r() * EmakiCanvas.h * 1.1 - 120, length = 150 + r() * 280
                brush.setAlpha(0.22 + r() * 0.4)
                brush.setLineCap(.round)
                brush.setLineWidth(0.7 + r() * 0.9)
                brush.move(to: CGPoint(x, y))
                brush.addLine(to: CGPoint(x - facing * length * sheet.slant, y + length))
                brush.strokePath()
            }
            stage.canvas.press(sheet.pigment, sheet.strength)
        }
    }
}
