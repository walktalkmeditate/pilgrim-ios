import CoreGraphics
import Foundation

/// The great flock: much talking. A huge sky and birds turning together.
extension EmakiPainter {
    static func flock(_ month: EmakiMonth) -> EmakiStage? {
        let isMoonRight = month.id % 2 != 0
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.82, glow: 1.25, skyReach: 0.8, glowHeight: 0.7, moonX: isMoonRight ? 0.68 : 0.3, moonY: 0.3, moonRadius: 0.095))
        else { return nil }
        // Here the moon's place decides the sides, not the stream of chance.
        let isLeft = stage.moon.x < 0.5, side: Double = isLeft ? 1 : -1
        func across(_ distance: Double) -> Double { 0.5 + side * distance }
        stage.shared(by: month.walks.filter { $0.talkMinutes > 0 }) { stage.apart(29) { paintTurningFlock(stage, isLeft: isLeft) } }
        stage.paintFarHills(atLeast: 5) { index, count, rise in
            let along = Double(index) / Double(count - 1)
            return EmakiRidge(
                x: EmakiCanvas.w * (0.02 + along), width: EmakiCanvas.w * 0.28,
                height: EmakiCanvas.h * EmakiMath.mix(0.02, 0.05, stage.r()) * rise,
                base: EmakiCanvas.h * (0.825 + 0.016 * along), seed: Double(index) * 5.1, tone: 0.5,
                pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.5)
        }
        stage.paintAir(horizon: 0.825)
        stage.place(EmakiSpots(
            gate: .init(across(0.02), 0.872, 66),
            grove: .init(across(-0.42), 0.862, 0.55),
            red: .init(across(-0.24), 0.866, 0.08),
            bloom: .init(across(-0.38), 0.868, 0.07),
            gold: (0.775, -side)))
        paintFlockWater(stage, isLeft: isLeft)
        stage.shared(by: month.walks) { paintFlockShore(stage, shore: isLeft ? 0.82 : 0.18, side: side) }
        return stage
    }

    private static func paintFlockWater(_ stage: EmakiStage, isLeft: Bool) {
        if let home = stage.returningWalk {
            let x = EmakiCanvas.w * (isLeft ? 0.36 : 0.64), y = EmakiCanvas.h * 0.925
            stage.owned(by: home) { _ = stage.paintReturningLake(home, x: x, y: y, width: EmakiCanvas.w * 0.5, tilt: 0.17) }
        } else if let walk = stage.month.walks.first {
            let shape = EmakiRiverShape(sway: 0.26, power: 1.4, nearWidth: 60)
            let stream = stage.riverPoints(walk, far: EmakiCanvas.h * 0.845, near: EmakiCanvas.h * 1.01, shape)
            stage.owned(by: walk) { stage.paintFlow(stream) }
        }
    }

    private static func paintFlockShore(_ stage: EmakiStage, shore: Double, side: Double) {
        let r = stage.r, width = EmakiCanvas.w, height = EmakiCanvas.h
        stage.canvas.paintRidge(EmakiRidge(
            x: shore * width, width: width * 0.36, height: 26, base: height * 0.915, seed: 6, tone: 0.95,
            pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.1, mist: 0.6))
        for index in 0..<3 {
            let tall = height * (0.1 + r() * 0.035), tilt = (r() - 0.5) * 0.6
            stage.canvas.sketchPine(x: width * (shore + Double(index - 1) * 0.075), y: height * 0.902, height: tall, r, lean: tilt)
        }
        stage.canvas.press(stage.ground.land, 1.3)
        stage.place(EmakiSpots(stones: .init(shore + side * 0.1, 0.925, 0.8), flowers: .init(shore - side * 0.1, 0.93, 0.9)))
        stage.paintPilgrim(x: width * (shore - side * 0.2), y: height * 0.912, height: 52, facing: -side)
    }

    /// One bird for every few seconds of talk, strung along a turning path.
    private static func paintTurningFlock(_ stage: EmakiStage, isLeft: Bool) {
        let r = stage.r, minutes = stage.month.walks.map(\.talkMinutes).reduce(0, +), brush = stage.brush
        let turn = flightPath(r, isLeft: isLeft), noise = EmakiNoise.shared
        for _ in 0..<min(3200, Int(minutes * 8)) {
            let t = r(), here = turn(t), next = turn(min(1, t + 0.02)), a = atan2(next.y - here.y, next.x - here.x)
            let swell = pow(sin(.pi * EmakiMath.clamp(t * 1.04)), 1.3)
            let band = 26 + 110 * swell * (0.55 + 0.9 * noise(t * 7 + Double(stage.month.id), 2))
            let out = (r() + r() + r() - 1.5) / 1.5 * band * 1.35, along = (r() - 0.5) * 60
            let x = here.x - sin(a) * out + cos(a) * along, y = here.y + cos(a) * out * 0.8 + sin(a) * along
            let k = (2.6 + 3.6 * r()) * EmakiMath.mix(0.75, 1.35, t), tilt = a * 0.25
            brush.setLineCap(.round)
            for side in [-1.0, 1.0] {
                brush.setAlpha(0.65 + r() * 0.35)
                brush.setLineWidth(k * 0.3)
                stage.strokeCurve(
                    from: CGPoint(x, y), control: CGPoint(x + side * k * 0.5, y - k * 0.65),
                    to: CGPoint(x + side * k * cos(tilt), y - k * 0.05 + side * k * sin(tilt)))
            }
        }
        stage.canvas.press(.sumi, 1.2)
    }

    /// A smooth curve through five loose places, one of three shapes.
    private static func flightPath(_ r: EmakiRandom, isLeft: Bool) -> (Double) -> CGPoint {
        // All three are drawn before one is chosen, so the choice never shifts the chance that follows.
        let shapes: [[CGPoint]] = [
            [(0.92, 0.13), (0.55, 0.2), (0.7, 0.4), (0.36, 0.55), (0.16, 0.62)],
            [(0.6, 0.1), (0.88, 0.22), (0.62, 0.36), (0.78, 0.52), (0.42, 0.64)],
            [(0.2, 0.6), (0.46, 0.66), (0.84, 0.52), (0.8, 0.28), (0.52, 0.13)]
        ].map { shape in
            shape.map { x, y in
                let px = EmakiMath.clamp((isLeft ? x : 1 - x) + (r() - 0.5) * 0.1 * 1.6, 0.06, 0.94)
                return CGPoint(px * EmakiCanvas.w, (y + (r() - 0.5) * 0.1) * EmakiCanvas.h)
            }
        }
        let path = shapes[Int(r() * 3)]
        func spline(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ f: Double) -> Double {
            let linear = (c - a) * f, square = (2 * a - 5 * b + 4 * c - d) * f * f, cube = (3 * b - a - 3 * c + d) * f * f * f
            return 0.5 * (2 * b + linear + square + cube)
        }
        return { t in
            let u = t * 4, index = min(3, Int(u)), f = u - Double(index)
            let a = path[max(0, index - 1)], b = path[index], c = path[index + 1], d = path[min(4, index + 2)]
            return CGPoint(spline(a.x, b.x, c.x, d.x, f), spline(a.y, b.y, c.y, d.y, f))
        }
    }
}
