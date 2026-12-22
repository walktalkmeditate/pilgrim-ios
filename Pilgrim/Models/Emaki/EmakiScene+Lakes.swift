import CoreGraphics
import Foundation

/// Lake country: every place walked holds water, with an island of pines.
extension EmakiPainter {
    static func lakes(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.3, skyReach: 0.3, moonY: 0.105, moonRadius: 0.06)) else { return nil }
        let width = EmakiCanvas.w, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        stage.paintFarHills(atLeast: 5) { index, count, rise in
            let along = Double(index) / Double(count - 1)
            return EmakiRidge(
                x: width * (0.08 + 0.88 * along + stage.r() * 0.08), width: width * 0.26,
                height: height * EmakiMath.mix(0.035, 0.085, stage.r()) * rise, base: height * (0.315 + 0.032 * along),
                seed: Double(month.id) + Double(index) * 4.4, tone: 0.34 + 0.2 * along,
                pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.7)
        }
        let sat = month.walks.map(\.sitMinutes).reduce(0, +)
        if sat > 8 {
            stage.paintMirror(below: height * 0.352, stillness: EmakiMath.clamp(sat / 60) * 0.4, pigment: stage.ground.water)
        }
        stage.paintAir(horizon: 0.33)
        stage.place(EmakiSpots(birds: .init(stage.across(-0.2), 0.205, 0.18), gold: (0.262, facing)))
        let phase = stage.r(), waters = waters(of: month), count = max(month.places ?? 0, waters.count)
        stage.place(shoreSpots(beside: waters, on: stage))

        var stand = (x: width / 2, y: height * 0.9, side: facing)
        for water in waters {
            stand = stage.apart(100 + water.number) {
                stage.shared(by: water.walks) { paintWalkedLake(water, of: count, phase: phase, on: stage) }
            }
        }
        let x = EmakiMath.clamp(stand.x, 60, width - 60)
        stage.place(EmakiSpots(
            stones: .init(EmakiMath.clamp(x / width + stand.side * 0.1, 0.1, 0.9), stand.y / height + 0.022, 0.8),
            flowers: .init(EmakiMath.clamp(x / width + stand.side * 0.02, 0.1, 0.9), stand.y / height + 0.035, 1)))
        stage.paintPilgrim(x: x, y: stand.y, height: 58, facing: stand.side)
        return stage
    }

    private struct Water {
        /// The newest walk here, as long as the longest.
        let lake: EmakiMonth.Walk
        let walks: [EmakiMonth.Walk]
        /// Counted from the farthest lake.
        let number: Int
        /// What stands on its island, or nil for a few pines.
        let earned: Earned?
    }

    private enum Earned: CaseIterable {
        case redTree, blossom, gate, grove

        func isEarned(by walk: EmakiMonth.Walk) -> Bool {
            switch self {
            case .redTree: walk.mark == .transformative
            case .blossom: walk.seekArrivals > 0
            case .gate: walk.honorArrival
            case .grove: walk.mark == .peaceful
            }
        }
    }

    /// One lake for each place, in the order of its newest walk.
    private static func waters(of month: EmakiMonth) -> [Water] {
        let lakes = month.walks.compactMap { newest -> (lake: EmakiMonth.Walk, walks: [EmakiMonth.Walk])? in
            guard let place = newest.place else { return (newest, [newest]) }
            let together = month.walks.filter { $0.place == place }
            guard together.last?.index == newest.index else { return nil }
            var lake = newest
            lake.km = together.map(\.km).max() ?? newest.km
            return (lake, together)
        }
        return lakes.enumerated().map { index, each in
            // Lotus leaves need the room an island would take.
            let isOpen = month.returningWalk == each.lake.index && EmakiLakeStage(visits: month.visits) >= .lotus
            return Water(
                lake: each.lake, walks: each.walks, number: month.places == nil ? index : each.lake.place ?? index,
                earned: isOpen ? nil : Earned.allCases.first { each.walks.contains(where: $0.isEarned) })
        }.sorted { $0.number < $1.number }
    }

    /// An island has room for one thing. What found none stands on the far shore.
    private static func shoreSpots(beside waters: [Water], on stage: EmakiStage) -> EmakiSpots {
        let shown = Set(waters.compactMap(\.earned))
        var spots = EmakiSpots()
        if !shown.contains(.redTree) { spots.red = .init(stage.across(-0.38), 0.362, 0.075) }
        if !shown.contains(.blossom) { spots.bloom = .init(stage.across(-0.2), 0.356, 0.062) }
        if !shown.contains(.gate) { spots.gate = .init(stage.across(0.02), 0.358, 56) }
        if !shown.contains(.grove) { spots.grove = .init(stage.across(0.24), 0.354, 0.5) }
        return spots
    }

    /// Returns where someone would stand on its shore.
    private static func paintWalkedLake(
        _ water: Water, of count: Int, phase: Double, on stage: EmakiStage
    ) -> (x: Double, y: Double, side: Double) {
        let r = stage.r, walk = water.lake, index = water.number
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
        if !isHome || EmakiLakeStage(visits: stage.month.visits) < .lotus {
            let island = CGPoint(x + side * wide * 0.1 * (r() - 0.3), y - wide * lake.tilt * 0.02)
            paintIsland(of: water, at: island, scale: EmakiMath.mix(0.42, 1.35, near), on: stage)
        }
        return (x - side * wide * 0.53, y + wide * lake.tilt * 0.12, side)
    }

    /// A tree or gate a walk earned stands in its own lake.
    private static func paintIsland(of water: Water, at place: CGPoint, scale: Double, on stage: EmakiStage) {
        let index = water.number, r = stage.r, x = place.x, y = place.y, paper = stage.canvas.paper, tint = stage.ground.water
        let overWater = EmakiPigment(paper.x * exp(-tint.x * 0.26), paper.y * exp(-tint.y * 0.26), paper.z * exp(-tint.z * 0.26))
        stage.veiled(overWater) {
            switch water.earned {
            case .redTree, .blossom:
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: 0)
                let pigment: EmakiPigment = water.earned == .redTree ? .leafRed : .blossomPink
                stage.paintBlossom(x: x, y: y - 5 * scale, height: 150 * scale, r, pigment: pigment)
            case .gate:
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: 0)
                stage.paintGate(x: x, y: y - 2 * scale, height: 78 * scale, tone: 0.85)
            case .grove: stage.paintIslet(x: x, y: y, scale: scale, r, pines: 5, lean: stage.lean)
            case nil:
                let pines = 1 + (index * 7 % 3 > 0 ? 1 : 0) + (index % 4 == 3 ? 1 : 0)
                stage.paintIslet(x: x, y: y, scale: scale, r, pines: pines, lean: stage.lean)
            }
        }
    }
}
