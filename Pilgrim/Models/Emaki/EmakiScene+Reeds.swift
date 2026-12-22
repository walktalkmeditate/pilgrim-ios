import CoreGraphics
import Foundation

/// Reeds in wind: windy walks. Tall reeds, all leaning one way.
extension EmakiPainter {
    static func reeds(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.64, glow: 1.2, skyReach: 0.58, glowHeight: 0.56, moonY: 0.27, moonRadius: 0.15)) else { return nil }
        let width = EmakiCanvas.w, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        stage.paintFarHills(atLeast: 4) { index, count, rise in
            EmakiRidge(
                x: width * (0.1 + 0.84 * Double(index) / Double(count - 1)), width: width * 0.3,
                height: height * EmakiMath.mix(0.025, 0.055, stage.r()) * rise, base: height * 0.655,
                seed: Double(index) * 3.3 + 1, tone: 0.3, pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.5)
        }
        stage.paintAir(horizon: 0.655)
        stage.place(EmakiSpots(
            gate: .init(stage.across(0.05), 0.715, 84),
            grove: .init(stage.across(0.33), 0.668, 0.8),
            red: .init(stage.across(0.37), 0.695, 0.125),
            bloom: .init(stage.across(0.2), 0.69, 0.1),
            birds: .init(stage.across(0.24), 0.36, 0.35),
            gold: (0.585, -facing)))
        if let walk = month.walks.first {
            let shape = EmakiRiverShape(endX: stage.isLeft ? 0.7 : 0.3, sway: 0.3, nearWidth: 70)
            let stream = stage.riverPoints(walk, far: height * 0.67, near: height * 0.99, shape)
            stage.owned(by: walk) { stage.paintFlow(stream, tone: 0.9) }
        }
        let speeds = month.walks.map(\.windSpeed).sorted(), middle = speeds.isEmpty ? 0 : speeds[speeds.count / 2]
        let wind = EmakiMath.clamp(middle / 12, 0.3, 1)
        stage.shared(by: month.walks) {
            for bed in ReedBed.all { paintReeds(bed, wind: wind, facing: facing, on: stage) }
        }
        stage.place(EmakiSpots(stones: .init(stage.across(0.25), 0.838, 0.9), flowers: .init(stage.across(0.39), 0.85, 1.1)))
        stage.paintPilgrim(x: width * (stage.isLeft ? 0.84 : 0.16), y: height * 0.815, height: 66, facing: -facing)
        paintDrift(facing: facing, on: stage)
        return stage
    }

    private struct ReedBed {
        let layer, count, tufts: Int
        let foot, tall, stem, tip, leaf, belly, tuft, ink, tuftInk: Double

        static let all = [
            ReedBed(layer: 0, count: 80, tufts: 16, foot: 0.8, tall: 0.2, stem: 1.6, tip: 0.6, leaf: 1, belly: 1.6, tuft: 0.7,
                    ink: 0.42, tuftInk: 0.55),
            ReedBed(layer: 1, count: 46, tufts: 34, foot: 0.93, tall: 0.36, stem: 3, tip: 1, leaf: 2, belly: 4, tuft: 1.1,
                    ink: 0.78, tuftInk: 0.95),
            ReedBed(layer: 2, count: 26, tufts: 80, foot: 1.04, tall: 0.62, stem: 5.6, tip: 1.6, leaf: 3, belly: 8, tuft: 2,
                    ink: 1.25, tuftInk: 1.35)
        ]

        /// Nearer beds crowd toward one side, so the view stays open.
        func place(_ chance: Double, isLeft: Bool) -> Double {
            guard layer > 0 else { return chance }
            let crowded = pow(chance, 1 + Double(layer) * 0.55) * (layer == 2 ? 0.92 : 1)
            // The nearest bed is mirrored twice and so always counts from its own edge.
            return layer == 2 ? crowded * 0.98 - 0.03 : (isLeft ? 1 - crowded : crowded)
        }
    }

    private static func paintReeds(_ bed: ReedBed, wind: Double, facing: Double, on stage: EmakiStage) {
        let r = stage.r, isLeft = stage.isLeft, y = EmakiCanvas.h * bed.foot
        var heads: [(tip: CGPoint, height: Double)] = []
        for _ in 0..<bed.count {
            let u = bed.place(r(), isLeft: isLeft)
            let open = isLeft ? EmakiMath.clamp(u) : 1 - EmakiMath.clamp(u)
            let h = EmakiCanvas.h * bed.tall * (0.55 + r() * 0.55) * (bed.layer == 2 ? EmakiMath.mix(1, 0.5, open) : 1)
            let x = u * EmakiCanvas.w, bend = h * EmakiMath.mix(0.22, 0.62, wind) * (0.75 + r() * 0.5) * facing
            let tip = CGPoint(x + bend, y - h)
            let stem = stage.curve(CGPoint(x, y), CGPoint(x + bend * 0.12, y - h * 0.62), tip, steps: 16)
            stage.brush.setAlpha(1)
            stage.taper(stem, from: bed.stem, to: bed.tip)
            for _ in 0..<(2 + Int(r() * 3)) {
                let a = stem[3 + Int(r() * 9)], length = h * (0.2 + r() * 0.2)
                let end = CGPoint(a.x + facing * length * (1 + wind * 0.2), a.y + length * (0.02 + r() * 0.22))
                let leaf = stage.curve(a, CGPoint(a.x + facing * length * 0.45, a.y - length * 0.42), end)
                stage.taper(leaf, from: bed.leaf, to: 0.3, belly: bed.belly)
            }
            heads.append((tip, h))
        }
        stage.canvas.press(bed.layer == 0 ? stage.ground.foot : stage.ground.leaf.blended(stage.ground.land, 0.4), bed.ink)
        for head in heads { sketchTuft(bed, at: head.tip, length: head.height * 0.19, facing: facing, on: stage) }
        stage.canvas.press(.rust.blended(.ochre, 0.35), bed.tuftInk)
    }

    private static func sketchTuft(_ bed: ReedBed, at tip: CGPoint, length: Double, facing: Double, on stage: EmakiStage) {
        let r = stage.r
        for _ in 0..<bed.tufts {
            let q = r(), x = tip.x + facing * length * q * 0.75 - facing * length * 0.25
            let y = tip.y - length * 0.12 * sin(q * 3) + q * q * length * 0.3, hair = length * (0.18 + r() * 0.24)
            stage.brush.setAlpha(0.3 + r() * 0.4)
            let end = CGPoint(x + facing * hair, y + hair * (0.1 + r() * 0.45))
            let line = stage.curve(CGPoint(x, y), CGPoint(x + facing * hair * 0.6, y - hair * 0.1), end, steps: 4)
            stage.taper(line, from: bed.tuft, to: 0.3)
        }
    }

    /// Seeds carried off on the wind.
    private static func paintDrift(facing: Double, on stage: EmakiStage) {
        let r = stage.r
        for _ in 0..<90 {
            let x = r() * EmakiCanvas.w, y = EmakiCanvas.h * (0.3 + r() * 0.42), length = 5 + r() * 12
            stage.brush.setAlpha(0.5)
            stage.taper([CGPoint(x, y), CGPoint(x + facing * length, y - length * 0.25)], from: 1.4, to: 0.4)
        }
        stage.canvas.press(.rust, 0.7)
    }
}
