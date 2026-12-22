import CoreGraphics
import Foundation

/// Lake country: every place walked holds water, with an island of pines.
extension EmakiPainter {
    static func lakes(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.3, skyReach: 0.3, moonY: 0.105, moonRadius: 0.06)) else { return nil }
        let r = stage.r, width = EmakiCanvas.w, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        stage.paintFarHills(atLeast: 5) { index, count, rise in
            let along = Double(index) / Double(count - 1)
            return EmakiRidge(
                x: width * (0.08 + 0.88 * along + r() * 0.08), width: width * 0.26,
                height: height * EmakiMath.mix(0.035, 0.085, r()) * rise, base: height * (0.315 + 0.032 * along),
                seed: Double(month.id) + Double(index) * 4.4, tone: 0.34 + 0.2 * along,
                pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.7)
        }
        let sat = month.walks.map(\.sitMinutes).reduce(0, +)
        if sat > 8 {
            stage.paintMirror(below: height * 0.352, stillness: EmakiMath.clamp(sat / 60) * 0.4, pigment: stage.ground.water)
        }
        stage.paintAir(horizon: 0.33)
        stage.place(EmakiSpots(birds: .init(stage.across(-0.2), 0.205, 0.18), gold: (0.262, facing)))

        let phase = r()
        var stand = (x: width / 2, y: height * 0.9, side: facing)
        let waters = waters(of: month.walks)
        for (index, water) in waters.enumerated() {
            stand = stage.shared(by: water.walks) { paintWalkedLake(water.lake, at: index, of: waters.count, phase: phase, on: stage) }
        }
        let x = EmakiMath.clamp(stand.x, 60, width - 60)
        stage.place(EmakiSpots(
            stones: .init(EmakiMath.clamp(x / width + stand.side * 0.1, 0.1, 0.9), stand.y / height + 0.022, 0.8),
            flowers: .init(EmakiMath.clamp(x / width + stand.side * 0.02, 0.1, 0.9), stand.y / height + 0.035, 1)))
        stage.paintPilgrim(x: x, y: stand.y, height: 58, facing: stand.side)
        return stage
    }

    /// One lake for each place, in the order of its newest walk, with whatever any of its walks earned.
    private static func waters(of walks: [EmakiMonth.Walk]) -> [(lake: EmakiMonth.Walk, walks: [EmakiMonth.Walk])] {
        walks.compactMap { newest in
            guard let place = newest.place else { return (newest, [newest]) }
            let together = walks.filter { $0.place == place }
            guard together.last?.index == newest.index else { return nil }
            var lake = newest
            lake.km = together.map(\.km).max() ?? newest.km
            lake.mark = together.last { $0.mark != nil }?.mark
            lake.seekArrivals = together.map(\.seekArrivals).reduce(0, +)
            lake.honorArrival = together.contains(where: \.honorArrival)
            return (lake, together)
        }
    }

    /// Returns where someone would stand on its shore.
    private static func paintWalkedLake(
        _ walk: EmakiMonth.Walk, at index: Int, of count: Int, phase: Double, on stage: EmakiStage
    ) -> (x: Double, y: Double, side: Double) {
        let r = stage.r
        let far = EmakiMath.clamp(Double(7 - count) / 14, 0, 0.3)
        let along = EmakiMath.mix(far, 1, Double(index) / Double(max(1, count - 1)))
        let q = EmakiMath.clamp(along - (count > 1 ? r() * 0.05 : -0.55)), near = pow(q, 1.25)
        let wide = EmakiCanvas.w * EmakiMath.mix(0.3, 0.86, near) * EmakiMath.mix(0.85, 1.1, EmakiMath.clamp(walk.km / 7))
        let u = (Double(index) * 0.618 + phase).truncatingRemainder(dividingBy: 1), side: Double = u > 0.5 ? 1 : -1
        let x = EmakiCanvas.w * EmakiMath.mix(EmakiMath.mix(0.14, 0.24, near), EmakiMath.mix(0.86, 0.76, near), u)
        let y = EmakiCanvas.h * EmakiMath.mix(0.38, 0.9, pow(q, 1.12))
        let isHome = walk.index == stage.returningWalk?.index
        let lake = isHome
            ? stage.paintReturningLake(walk, x: x, y: y, width: wide, tilt: EmakiMath.mix(0.24, 0.34, near))
            : stage.paintLake(walk, x: x, y: y, width: wide, tilt: EmakiMath.mix(0.2, 0.3, near), depth: 0.55)
        // Lotus leaves need the room an island would take.
        if !isHome || EmakiLakeStage(visits: stage.month.visits) < .lotus {
            let island = CGPoint(x + side * wide * 0.1 * (r() - 0.3), y - wide * lake.tilt * 0.02)
            paintIsland(of: walk, number: index, at: island, scale: EmakiMath.mix(0.42, 1.35, near), on: stage)
        }
        return (x - side * wide * 0.53, y + wide * lake.tilt * 0.12, side)
    }

    /// A tree or gate the walk earned stands in its own lake.
    private static func paintIsland(
        of walk: EmakiMonth.Walk, number index: Int, at place: CGPoint, scale: Double, on stage: EmakiStage
    ) {
        let r = stage.r, x = place.x, y = place.y, paper = stage.canvas.paper, water = stage.ground.water
        let overWater = EmakiPigment(paper.x * exp(-water.x * 0.26), paper.y * exp(-water.y * 0.26), paper.z * exp(-water.z * 0.26))
        let earned: EmakiPigment? = walk.mark == .transformative ? .leafRed : (walk.seekArrivals > 0 ? .blossomPink : nil)
        stage.veiled(overWater) {
            if let earned {
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: 0)
                stage.paintBlossom(x: x, y: y - 5 * scale, height: 150 * scale, r, pigment: earned)
            } else if walk.honorArrival {
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: 0)
                stage.paintGate(x: x, y: y - 2 * scale, height: 78 * scale, tone: 0.85)
            } else {
                let grove = 1 + (index * 7 % 3 > 0 ? 1 : 0) + (index % 4 == 3 ? 1 : 0)
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: walk.mark == .peaceful ? 5 : grove, lean: stage.lean)
            }
        }
    }
}
