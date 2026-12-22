import CoreGraphics
import Foundation

/// Flower meadow: many photos. Wildflowers close to the eye, in the photos' own colors.
extension EmakiPainter {
    static func meadow(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.33, skyReach: 0.33, moonY: 0.125, moonRadius: 0.064)) else { return nil }
        let width = EmakiCanvas.w, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        stage.paintFarHills(atLeast: 5) { index, count, rise in
            EmakiRidge(
                x: width * (0.05 + 0.96 * Double(index) / Double(count - 1)), width: width * 0.28,
                height: height * EmakiMath.mix(0.03, 0.07, stage.r()) * rise, base: height * 0.345, seed: Double(index) * 3.7,
                tone: 0.36, pigment: stage.ground.land, foot: stage.ground.foot, sharp: 0.6)
        }
        let noise = EmakiNoise.shared
        stage.wash(stage.ground.leaf) { x, y in
            if y < height * 0.35 { return 0 }
            let nearness = 0.1 + 0.3 * EmakiMath.smoothstep(0.35, 1, y / height)
            return EmakiMath.smoothstep(height * 0.35, height * 0.42, y) * nearness * (0.6 + 0.8 * noise.fractal(x * 0.005, y * 0.012))
        }
        var path: [EmakiRiverPoint] = []
        if let walk = month.walks.last {
            let shape = EmakiRiverShape(startX: stage.isLeft ? 0.6 : 0.4, endX: stage.isLeft ? 0.32 : 0.68, sway: 0.18, nearWidth: 34)
            path = stage.riverPoints(walk, far: height * 0.355, near: height * 0.72, shape)
            stage.owned(by: walk) { stage.paintFlow(path) }
        }
        stage.paintAir(horizon: 0.345)
        stage.place(EmakiSpots(
            gate: .init(stage.across(0.33), 0.408, 66),
            grove: .init(stage.across(0.38), 0.385, 0.55),
            red: .init(stage.across(-0.36), 0.425, 0.095),
            bloom: .init(stage.across(-0.2), 0.412, 0.075),
            stones: .init(stage.across(0.26), 0.44, 0.7),
            birds: .init(stage.across(-0.05), 0.225, 0.16),
            gold: (0.278, -facing)))
        stage.paintPilgrim(x: crossing(path, height * 0.445).x + facing * 62, y: height * 0.447, height: 46, facing: -facing)
        let blooms = stage.marks.photos.map { Bloom(of: $0.walk, photo: $0.colors) }
        for bed in FlowerBed.all { plant(bed, with: blooms, on: stage) }
        return stage
    }

    private struct Bloom {
        let walk: EmakiMonth.Walk
        let petal, heart: EmakiPigment
        let isPale: Bool
        /// Made from the colors alone, so a photo keeps its flowers when others come or go.
        let key, kind: Int
        private let drift: (x: Double, y: Double)

        init(of walk: EmakiMonth.Walk, photo: [[Double]]) {
            self.walk = walk
            let main = photo[0], accent = photo.count > 1 ? photo[1] : photo[0]
            petal = EmakiInk.matching(red: main[0], green: main[1], blue: main[2]).blended(.slate, 0.16)
            heart = EmakiInk.matching(red: accent[0], green: accent[1], blue: accent[2])
            isPale = main.reduce(0, +) > 600
            key = (main + accent).reduce(0) { ($0 * 31 + Int($1.rounded())) % 1_000_003 }
            let r = EmakiRandom(key)
            kind = Int(r() * 3)
            drift = (r() * 200, r() * 200)
        }

        /// How strongly it grows here. Neighbors come out alike, so the meadow grows in drifts and not in confetti.
        func strength(_ x: Double, _ y: Double, layer: Int) -> Double {
            EmakiNoise.shared(x * 0.006 + Double(layer) * 3 + drift.x, y * 0.004 + drift.y)
        }
    }

    private struct FlowerBed {
        let layer, count: Int
        let top, bottom: Double
        var nearness: Double { Double(layer) / 4 }

        static let all = [
            FlowerBed(layer: 0, count: 260, top: 0.4, bottom: 0.5), FlowerBed(layer: 1, count: 170, top: 0.5, bottom: 0.64),
            FlowerBed(layer: 2, count: 90, top: 0.62, bottom: 0.82), FlowerBed(layer: 3, count: 40, top: 0.8, bottom: 1),
            FlowerBed(layer: 4, count: 17, top: 1, bottom: 1.16)
        ]
    }

    private struct Flower {
        let x, y, radius, turn: Double
        let bloom: Int
    }

    private static func plant(_ bed: FlowerBed, with blooms: [Bloom], on stage: EmakiStage) {
        let flowers = sketchStems(bed, blooms, on: stage)
        sketchGrass(bed, on: stage)
        stage.shared(by: stage.month.walks) { stage.canvas.press(stage.ground.leaf, EmakiMath.mix(0.55, 1.05, bed.nearness)) }
        for (index, bloom) in blooms.enumerated() {
            let mine = flowers.filter { $0.bloom == index }
            if mine.isEmpty { continue }
            stage.owned(by: bloom.walk) {
                stage.apart(bloom.key + bed.layer) { paint(mine, as: bloom, seeds: bed.layer > 2 ? 14 : 2, on: stage) }
            }
        }
    }

    private static func sketchStems(_ bed: FlowerBed, _ blooms: [Bloom], on stage: EmakiStage) -> [Flower] {
        let r = stage.r, q = bed.nearness, brush = stage.brush
        return (0..<bed.count).map { _ in
            let x = r() * EmakiCanvas.w, y = EmakiCanvas.h * EmakiMath.mix(bed.top, bed.bottom, r())
            let h = EmakiCanvas.h * EmakiMath.mix(0.012, 0.34, pow(q, 1.5)) * (0.65 + r() * 0.6), bend = (r() - 0.5) * h * 0.28
            let radius = EmakiMath.mix(3, 52, pow(q, 1.6)) * (0.65 + r() * 0.6)
            brush.setAlpha(0.9)
            let stem = stage.curve(CGPoint(x, y), CGPoint(x - bend * 0.3, y - h * 0.6), CGPoint(x + bend, y - h))
            stage.taper(stem, from: EmakiMath.mix(0.6, 4, q), to: EmakiMath.mix(0.4, 2, q))
            if bed.layer > 1 {
                for _ in 0..<2 {
                    let from = y - h * (0.2 + r() * 0.4), side: Double = r() < 0.5 ? -1 : 1, length = h * 0.26
                    let leaf = stage.curve(
                        CGPoint(x, from), CGPoint(x + side * length * 0.4, from - length * 0.7),
                        CGPoint(x + side * length * 0.8, from - length * 0.6))
                    stage.taper(leaf, from: 1, to: 0.4, belly: EmakiMath.mix(2, 11, q))
                }
            }
            let strengths = blooms.map { $0.strength(x, y, layer: bed.layer) }, most = strengths.max()
            return Flower(x: x + bend, y: y - h, radius: radius, turn: r() * 6, bloom: strengths.firstIndex { $0 == most } ?? 0)
        }
    }

    private static func sketchGrass(_ bed: FlowerBed, on stage: EmakiStage) {
        let r = stage.r, q = bed.nearness
        for _ in 0..<Int((Double(bed.count) * 2.2).rounded(.up)) {
            let x = r() * EmakiCanvas.w, y = EmakiCanvas.h * EmakiMath.mix(bed.top, bed.bottom, r())
            let h = EmakiCanvas.h * EmakiMath.mix(0.012, 0.2, pow(q, 1.4)) * (0.5 + r() * 0.7)
            stage.brush.setAlpha(0.55)
            let blade = stage.curve(CGPoint(x, y), CGPoint(x, y - h * 0.6), CGPoint(x + (r() - 0.5) * h * 0.6, y - h))
            stage.taper(blade, from: EmakiMath.mix(0.7, 4, q), to: 0.3)
        }
    }

    private static func paint(_ flowers: [Flower], as bloom: Bloom, seeds: Int, on stage: EmakiStage) {
        let r = stage.r, brush = stage.brush
        brush.setAlpha(1)
        for flower in flowers { sketchPetals(flower, kind: bloom.kind, on: stage) }
        stage.canvas.wipe(stage.canvas.paper, 0.9)
        for flower in flowers {
            brush.setAlpha(0.34)
            sketchPetals(flower, kind: bloom.kind, scale: 1.02, on: stage)
            brush.setAlpha(0.26)
            sketchPetals(flower, kind: bloom.kind, scale: 0.72, turn: 0.3, on: stage)
        }
        stage.canvas.press(bloom.petal, bloom.isPale ? 0.55 : 0.95, grain: 0.3)
        for flower in flowers {
            brush.setAlpha(0.9)
            for _ in 0..<seeds {
                let x = flower.x + (r() + r() - 1) * flower.radius * 0.24, y = flower.y + (r() + r() - 1) * flower.radius * 0.18
                let radius = max(0.7, flower.radius * 0.055)
                stage.ellipse(x, y, radius, radius)
            }
        }
        stage.canvas.press(bloom.heart, 1.5, grain: 0.2)
    }

    private static func sketchPetals(
        _ flower: Flower, kind: Int, scale: Double = 1, turn: Double = 0, on stage: EmakiStage
    ) {
        // Seeded by the flower's place, so every pass over it lands on the same petals.
        let r = EmakiRandom(Int(flower.x * 131 + flower.y * 17)), radius = flower.radius * scale, isDaisy = kind == 1
        let count = [5, 13, 6][kind], flat = 0.55 + 0.35 * r(), reach = radius * (isDaisy ? 0.62 : 0.48)
        for index in 0..<count {
            let a = flower.turn + turn + Double(index) * 6.283 / Double(count) + (r() - 0.5) * 0.2
            stage.ellipse(
                flower.x + cos(a) * reach, flower.y + sin(a) * reach * flat, radius * (isDaisy ? 0.42 : 0.5),
                radius * (isDaisy ? 0.13 : 0.36), turn: atan2(sin(a) * flat, cos(a)))
        }
    }
}
