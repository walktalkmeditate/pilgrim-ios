import CoreGraphics
import Foundation

/// High range: many released walks, or a big climb. Mountains rise up the page.
extension EmakiPainter {
    static func range(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.36, skyReach: 0.34, glowHeight: 0.22, moonY: 0.125, moonRadius: 0.062)) else { return nil }
        let facing: Double = stage.isLeft ? 1 : -1
        raiseMountains(stage)
        stage.paintAir(horizon: 0.4)
        stage.place(EmakiSpots(
            gate: .init(stage.across(0.02), 0.868, 58),
            grove: .init(stage.across(0.36), 0.8, 0.62),
            red: .init(stage.across(-0.38), 0.925, 0.105),
            bloom: .init(stage.across(0.36), 0.905, 0.085),
            birds: .init(stage.across(-0.22), 0.235, 0.15),
            gold: (0.565, facing)))
        if let home = stage.returningWalk {
            let width = EmakiCanvas.w, y = EmakiCanvas.h * 0.945
            stage.owned(by: home) {
                _ = stage.paintReturningLake(home, x: width * (stage.isLeft ? 0.58 : 0.42), y: y, width: width * 0.5, tilt: 0.19)
            }
            stage.paintPilgrim(x: width * (stage.isLeft ? 0.2 : 0.8), y: y, height: 50, facing: facing)
        } else if let walk = month.walks.last {
            paintPath(of: walk, facing: facing, on: stage)
        }
        return stage
    }

    /// The newest walk comes down out of the mountains as a stream.
    private static func paintPath(of walk: EmakiMonth.Walk, facing: Double, on stage: EmakiStage) {
        let shape = EmakiRiverShape(
            startX: stage.across(-0.14), endX: stage.across(0.12), sway: 0.16, power: 1.2, farWidth: 1, nearWidth: 48)
        let stream = stage.riverPoints(walk, far: EmakiCanvas.h * 0.885, near: EmakiCanvas.h * 1.02, shape)
        stage.owned(by: walk) { stage.paintFlow(stream) }
        stage.place(EmakiSpots(stones: .init(stage.across(-0.19), 0.965, 0.8), flowers: .init(stage.across(0.2), 0.965, 0.9)))
        // A walk too short to draw leaves no stream to stand beside.
        let here = stream.count > 70 ? stream[70] : EmakiRiverPoint(x: stage.across(-0.1) * EmakiCanvas.w, y: EmakiCanvas.h * 0.93, halfWidth: 0)
        stage.paintPilgrim(x: here.x - facing * 70, y: here.y + 8, height: 46, facing: facing)
    }

    private struct Climb {
        let owner: EmakiOwner
        let height: Double
        let profile: [Double]?
    }

    /// Tiers from far to near. The month's highest walks take the middle of each tier.
    private static func raiseMountains(_ stage: EmakiStage) {
        let month = stage.month, r = stage.r
        // Released walks have no climb left, so each stands for a modest hill.
        let climbs = month.walks.map { Climb(owner: .walk($0.index), height: $0.climb, profile: $0.profile) }
            + month.released.indices.map { Climb(owner: .released($0), height: 60, profile: nil) }
        let top = climbs.map(\.height).max() ?? 0, highest = top == 0 ? 1 : top
        let tiers = 5 + Int(r() * 3), perTier = min(5, (climbs.count + tiers - 1) / tiers)
        var waiting = climbs.enumerated().sorted { ($0.element.height, $0.offset) < ($1.element.height, $1.offset) }.map(\.element)[...]
        let summit = EmakiMath.clamp((stage.isLeft ? 0.7 : 0.3) + (r() - 0.5) * 0.34, 0.16, 0.84)
        let swing = 0.15 + r() * 0.17, tall = 0.85 + r() * 0.4
        let snow = month.walks.contains { $0.condition == .snow } ? 0.8 : 0
        for tier in 0..<tiers {
            let q = Double(tier) / Double(tiers - 1), base = EmakiCanvas.h * EmakiMath.mix(0.4, 0.87, pow(q, 1.05))
            let step = tier == 0 ? 0 : (tier % 2 == 1 ? -1 : 0.75) * swing * (1 + r() * 0.7)
            let focus = EmakiMath.clamp(summit + step * (summit > 0.5 ? 1 : -1), 0.12, 0.88)
            let main = waiting.popLast() ?? (climbs.isEmpty ? nil : climbs[tier % climbs.count])
            for place in 0..<perTier {
                let seed = Double(month.id) + Double(tier) * 7.3 + Double(place) * 3.1
                let depth = EmakiMath.mix(0.34, 0.98, pow(q, 1.2))
                guard let main, place == perTier - 1 else {
                    let small = waiting.popFirst() ?? main
                    let side: Double = place % 2 == 1 ? 1 : -1
                    let x = focus + side * (0.16 + 0.13 * Double(place)) + (r() - 0.5) * 0.08
                    let height = EmakiMath.mix(0.105, 0.085, q) * (0.7 + r() * 0.5)
                    let ridge = EmakiRidge(
                        x: EmakiMath.clamp(x, -0.05, 1.05) * EmakiCanvas.w, width: EmakiCanvas.w * EmakiMath.mix(0.2, 0.3, q),
                        height: EmakiCanvas.h * height, base: base + 16, seed: seed, tone: depth * 0.8,
                        pigment: stage.ground.land, foot: stage.ground.foot, snow: snow, sharp: 1.1, mist: 1.05)
                    stage.owned(by: small.map { [$0.owner] } ?? []) { stage.canvas.paintRidge(ridge) }
                    continue
                }
                let share = 0.72 + 0.28 * main.height / highest
                let height = (tier == 0 ? tall : 1) * EmakiMath.mix(0.225, 0.17, q) * share
                let ridge = EmakiRidge(
                    x: focus * EmakiCanvas.w, width: EmakiCanvas.w * EmakiMath.mix(0.3, 0.42, q), height: EmakiCanvas.h * height,
                    base: base, seed: seed, tone: depth, pigment: stage.ground.land, foot: stage.ground.foot,
                    snow: snow, sharp: 1.75, mist: 1.05, profile: main.profile.map(outline))
                stage.owned(by: [main.owner]) { stage.canvas.paintRidge(ridge) }
            }
            if tier < tiers - 1 {
                stage.canvas.paintMist(at: base + 12, height: 22 + 14 * q, amount: 0.62, seed: Double(tier) * 3)
            }
        }
    }

    /// The walk's own elevation, softened so a flat walk is still a hill.
    private static func outline(_ profile: [Double]) -> (Double) -> Double {
        { along in
            let place = along * Double(profile.count - 1), index = max(0, min(profile.count - 2, Int(place)))
            guard profile.count > 1 else { return 1 }
            return 0.55 + 0.45 * EmakiMath.mix(profile[index], profile[index + 1], place - Double(index))
        }
    }
}
