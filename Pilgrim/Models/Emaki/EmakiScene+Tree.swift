import CoreGraphics
import Foundation

/// One great tree: very few walks. A single tree and open paper.
extension EmakiPainter {
    static func tree(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.62, skyDensity: 0.75, skyReach: 0.5, moonY: 0.235, moonRadius: 0.15)) else { return nil }
        let width = EmakiCanvas.w, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        paintTreeDistance(stage)
        stage.place(EmakiSpots(gold: (0.625, -facing)))
        if let home = stage.returningWalk {
            stage.owned(by: home) {
                _ = stage.paintReturningLake(home, x: width * (stage.isLeft ? 0.36 : 0.64), y: height * 0.9, width: width * 0.58, tilt: 0.27)
            }
        } else if let walk = month.walks.first {
            let x = width * (stage.isLeft ? 0.34 : 0.66), y = height * 0.895
            stage.owned(by: walk) { _ = stage.paintLake(walk, x: x, y: y, width: width * 0.5, tilt: 0.26, depth: 0.35) }
        }
        let foot = CGPoint(width * (stage.isLeft ? 0.62 : 0.38), height * 0.765), tall = height * 0.5
        let dress = GreatTree(month: month, marks: stage.marks, leaf: stage.ground.leaf, roll: stage.r())
        stage.shared(by: month.walks) {
            switch dress.kind {
            case .pine: stage.paintGreatPine(at: foot, height: tall, leaning: -facing, isSnowy: dress.isCold)
            case .willow: stage.paintGreatWillow(at: foot, height: tall, leaning: -facing)
            case .bare, .broad, .ginkgo: stage.paintCrown(dress, at: foot, height: tall, leaning: -facing)
            }
        }
        stage.canvas.paintRidge(EmakiRidge(
            x: foot.x, width: width * 0.44, height: 24, base: foot.y + 22, seed: Double(month.id) + 2, tone: 0.85,
            pigment: stage.ground.land, foot: stage.ground.foot, rough: 2, sharp: 0.1, mist: 0.8))
        if dress.kind == .broad || dress.kind == .ginkgo { stage.paintFallenLeaves(dress.pigment, under: foot, height: tall) }
        stage.place(EmakiSpots(
            gate: .init(stage.across(-0.36), 0.778, 92),
            stones: .init(stage.across(-0.24), 0.8, 0.9),
            flowers: .init(stage.across(-0.14), 0.815, 1),
            birds: .init(stage.across(-0.3), 0.43, 0.3)))
        stage.paintPilgrim(x: foot.x - facing * 118, y: foot.y + 22, height: 62, facing: facing)
        return stage
    }

    private static func paintTreeDistance(_ stage: EmakiStage) {
        if !stage.month.released.isEmpty {
            stage.paintFarHills(atLeast: 3) { index, count, rise in
                let place = (Double(index) * 0.618 + 0.2).truncatingRemainder(dividingBy: 1)
                return EmakiRidge(
                    x: EmakiCanvas.w * (0.04 + 0.92 * place), width: EmakiCanvas.w * 0.3,
                    height: EmakiCanvas.h * EmakiMath.mix(0.045, 0.085, stage.r()) * rise,
                    base: EmakiCanvas.h * (0.655 + 0.01 * Double(index) / Double(count)),
                    seed: Double(stage.month.id) + Double(index) * 4.7, tone: 0.3,
                    pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.8)
            }
        }
        stage.paintAir(horizon: 0.655)
    }
}

/// Which tree this moon grows, and what color it wears.
struct GreatTree {
    let kind: EmakiTree
    let isCold: Bool
    let pigment: EmakiPigment

    init(month: EmakiMonth, marks: EmakiMarks, leaf: EmakiPigment, roll: Double) {
        let day = month.dayOfYear, isDressed = marks.hasRedTree || marks.hasBlossom
        // A tree that turned red or blossomed did so whatever the season.
        isCold = Self.isWinter(day) && !isDressed
        kind = month.tree ?? Self.kind(on: day, marks: marks, roll: roll)
        if kind == .ginkgo {
            pigment = .ochre.blended(.rust, 0.12)
        } else if marks.hasRedTree {
            pigment = .leafRed
        } else if marks.hasBlossom {
            pigment = .rose
        } else if isCold {
            pigment = leaf
        } else {
            pigment = day > 255 ? .rust : (day < 135 ? .rose : leaf)
        }
    }

    static func kind(on day: Double, marks: EmakiMarks, roll: Double) -> EmakiTree {
        if marks.hasRedTree || marks.hasBlossom { return .broad }
        if marks.hasGrove { return .pine }
        if isWinter(day) { return roll < 0.5 ? .bare : .pine }
        if day < 135 { return roll < 0.65 ? .broad : .willow }
        if day <= 255 { return roll < 0.34 ? .broad : (roll < 0.67 ? .pine : .willow) }
        return roll < 0.5 ? .broad : .ginkgo
    }

    private static func isWinter(_ day: Double) -> Bool { day < 60 || day > 335 }
}
