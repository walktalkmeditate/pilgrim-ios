import CoreGraphics
import Foundation

/// River valley: the longest walk comes down from the hills to your feet.
extension EmakiPainter {
    static func river(_ month: EmakiMonth) -> EmakiStage? {
        guard let stage = EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.33, glow: 1.1, skyReach: 0.34, moonY: 0.13, moonRadius: 0.07)) else { return nil }
        let r = stage.r, height = EmakiCanvas.h, facing: Double = stage.isLeft ? 1 : -1
        stage.paintReleasedRange(base: 0.345)
        stage.paintAir(horizon: 0.36)
        stage.place(EmakiSpots(birds: .init(stage.across(-0.18), 0.235, 0.15)))
        guard let longest = month.walks.max(by: { $0.km < $1.km }) else { return stage }
        var shape = EmakiRiverShape()
        shape.startX = 0.5 + facing * r() * 0.3
        shape.endX = 0.5 + (r() - 0.5) * 0.44
        shape.sway = 0.18 + r() * 0.16
        shape.nearWidth = 70 + r() * 55
        shape.power = 1.45 + r() * 0.3
        let stream = stage.riverPoints(longest, far: height * 0.375, near: height * 1.04, shape)
        stage.owned(by: longest) { stage.paintFlow(stream) }
        let others = month.walks.filter { $0.index != longest.index }
        paintBanks(of: others.isEmpty ? [longest] : others, along: stream, on: stage)
        paintShore(of: stream, facing: facing, on: stage)
        return stage
    }

    /// The step of a stream that crosses this height on the page.
    static func crossing(_ stream: [EmakiRiverPoint], _ y: Double) -> EmakiRiverPoint {
        stream.min { abs($0.y - y) < abs($1.y - y) } ?? EmakiRiverPoint(x: EmakiCanvas.w / 2, y: y, halfWidth: 0)
    }

    private static func paintBanks(of walks: [EmakiMonth.Walk], along stream: [EmakiRiverPoint], on stage: EmakiStage) {
        let r = stage.r, count = 8 + Int(r() * 4), beat = Int(r() * 3)
        for index in 0..<count {
            stage.shared(by: EmakiStage.turn(index, of: count, among: walks)) { paintBank(index, of: count, beat: beat, along: stream, on: stage) }
        }
    }

    private static func paintBank(_ index: Int, of count: Int, beat: Int, along stream: [EmakiRiverPoint], on stage: EmakiStage) {
        let r = stage.r
        let q = Double(index) / Double(count - 1), y = EmakiCanvas.h * EmakiMath.mix(0.395, 0.9, pow(q, 1.3))
        let water = crossing(stream, y), side: Double = water.x > EmakiCanvas.w * 0.5 ? -1 : 1
        let width = EmakiCanvas.w * EmakiMath.mix(0.22, 0.4, q), turned = (index + beat) % 3 == 2 ? -side : side
        stage.canvas.paintRidge(EmakiRidge(
            x: water.x + turned * (water.halfWidth * 0.8 + width * 0.9), width: width,
            height: EmakiCanvas.h * EmakiMath.mix(0.04, 0.135, q) * (0.8 + r() * 0.4), base: y,
            seed: Double(stage.month.id) + Double(index) * 5.7, tone: EmakiMath.mix(0.42, 0.92, q),
            pigment: stage.ground.land, foot: stage.ground.foot, sharp: EmakiMath.mix(0.9, 0.5, q), mist: 0.95))
        guard index % 3 == 1 else { return }
        let scale = EmakiMath.mix(0.45, 1.2, q)
        for pine in 0..<3 {
            let away = water.halfWidth + (40 + Double(pine) * 34) * scale
            let height = 125 * scale * (0.7 + r() * 0.5), tilt = (r() - 0.5) * 0.5
            stage.canvas.sketchPine(x: water.x - turned * away, y: y + Double(pine) * 4, height: height, r, lean: tilt)
        }
        stage.canvas.press(stage.ground.land, 1.2, grain: 0.35)
    }

    private static func paintShore(of stream: [EmakiRiverPoint], facing: Double, on stage: EmakiStage) {
        let end = crossing(stream, EmakiCanvas.h * 0.935), side: Double = end.x > EmakiCanvas.w * 0.5 ? -1 : 1
        func bank(_ y: Double, _ side: Double, _ gap: Double) -> Double {
            let water = crossing(stream, EmakiCanvas.h * y)
            return EmakiMath.clamp((water.x + side * (water.halfWidth + gap)) / EmakiCanvas.w, 0.07, 0.93)
        }
        stage.place(EmakiSpots(
            gate: .init(bank(0.845, -side, 85), 0.85, 105),
            grove: .init(bank(0.5, side, 110), 0.5, 0.55),
            red: .init(bank(0.735, side, 110), 0.745, 0.105),
            bloom: .init(bank(0.6, -side, 90), 0.61, 0.085),
            stones: .init(bank(0.945, -side, 90), 0.965, 1),
            flowers: .init(bank(0.91, side, 120), 0.975, 1.1),
            gold: (0.52, facing)))
        let x = EmakiMath.clamp(end.x + side * (end.halfWidth + 70), 60, EmakiCanvas.w - 60)
        stage.paintPilgrim(x: x, y: EmakiCanvas.h * 0.945, height: 62, facing: -side)
    }
}
