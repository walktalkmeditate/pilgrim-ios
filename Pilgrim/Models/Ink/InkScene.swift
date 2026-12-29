import CoreGraphics
import Foundation

/// One walk with a painting of its own: its water as large as the page, at the hour it was walked. Plain values, like a page.
struct InkScene: Equatable, Sendable {
    var paper: InkPaper
    var dayOfYear, sunElevation: Double
    /// A walk that was too short to draw has an empty route, and shows the trail instead.
    var walk: EmakiMonth.Walk
    var visits: Int
    var trace: InkTrace?
    var seed: Int

    var hasBirds: Bool { walk.talkMinutes > 2 }
    var hasWater: Bool { !walk.route.isEmpty }
    /// Where the sky is dark, words over it are light on every paper.
    var isDarkAbove: Bool { paper != .light || sunElevation < -3 }

    /// The middle of the birds and how far around it a touch still counts, on a page 1000 wide.
    static let birds = CGRect(x: 170, y: 520, width: 380, height: 190)
}

extension InkScene {
    /// Nil when the walk is not on this land, or was released.
    init?(of id: UUID, in roll: EmakiRoll, on land: InkLand, paper: InkPaper) {
        guard let index = roll.book.walks.firstIndex(where: { $0.id == id }), !roll.book.walks[index].isReleased,
              let place = land.places.first(where: { $0.walk.id == id }), let moon = land.moons.first(where: { $0.index == place.moon })
        else { return nil }
        let sun = roll.book.sun(of: index)
        self.init(
            paper: paper, dayOfYear: moon.dayOfYear, sunElevation: sun, walk: EmakiBook.painted(place.walk, at: 0, sun: sun) { _ in nil },
            visits: place.visits, trace: place.trace, seed: InkLand.seed(of: place.walk))
    }
}

extension InkScene {
    /// Where its water lies on the page.
    var water: (x: Double, y: Double, width: Double, tilt: Double) {
        guard walk.isLoop else { return (500, 1110, 800, 0.62) }
        let ys = walk.route.map { $0[1] }, xs = walk.route.map { $0[0] }
        let across = (xs.max() ?? 0) - (xs.min() ?? 0), down = (ys.max() ?? 0) - (ys.min() ?? 0)
        return (480, 1110, 660, EmakiMath.clamp(across > 0 ? down / across * 0.7 : 0.45, 0.2, 0.6))
    }

    /// The way of a walk too short to draw, from far away to the walker.
    var trail: [EmakiRiverPoint] {
        (0...90).map { step in
            let t = Double(step) / 90, near = t * t
            return EmakiRiverPoint(
                x: 470 + 330 * near + sin(t * 7 + Double(seed % 7)) * EmakiMath.mix(20, 95, t) * (1 - near * 0.6),
                y: EmakiMath.mix(845, 1400, near), halfWidth: EmakiMath.mix(2.5, 20, near))
        }
    }

    /// The way that was walked as it lies on the page, on a picture of this width.
    func way(in width: Double) -> [(x: Double, y: Double)] {
        let scale = width / EmakiCanvas.w, place = water
        guard hasWater else { return trail.map { ($0.x * scale, $0.y * scale) } }
        let line = walk.isLoop
            ? EmakiStage.shore(of: walk.route, x: place.x, y: place.y, width: place.width, tilt: place.tilt)
            : EmakiStage.middleLine(of: walk.route, x: place.x, y: place.y, width: place.width * 0.88, tilt: place.tilt)
        return line.map { (Double($0.x) * scale, Double($0.y) * scale) }
    }
}

extension InkPainter {
    /// Slow enough that callers must stay off the main thread.
    /// `isBare` leaves out what the walk itself brought: its water, what it left and what was said.
    static func paint(_ scene: InkScene, isBare: Bool = false) -> CGImage? {
        var month = blank
        (month.id, month.dayOfYear, month.sunElevation) = (scene.seed, scene.dayOfYear, scene.sunElevation)
        var setting = EmakiSetting(horizon: 0.52)
        // The words stand on the left.
        (setting.isLeft, setting.moonX, setting.moonY, setting.moonRadius) = (false, 0.822, 0.15, 0.088)
        guard let stage = EmakiStage(month: month, setting: setting) else { return nil }
        let canvas = stage.canvas, isNight = scene.paper != .light, marks = EmakiMarks([scene.walk])
        canvas.isWindow = true
        paintHills(of: scene, on: stage)
        stage.paintAir(horizon: 0.5, marks: marks)
        if isNight {
            // The moon is where a page of the land would have it, a little higher.
            canvas.dim(InkPage(
                number: 0, paper: scene.paper,
                skies: [.init(moon: 0, top: InkPage.height + 25, dayOfYear: scene.dayOfYear, sunElevation: scene.sunElevation, isMoonLeft: false)],
                hills: [], waters: [], passes: [], trailFrom: 0, trailTo: 0, dots: []))
        }
        stage.veiled(isNight ? nightWater : canvas.paper) {
            if let trace = scene.trace, !isBare {
                let mark = InkPage.Mark(x: 868, base: 0, height: 205, trace: trace, dayOfYear: scene.dayOfYear, seed: scene.seed)
                stage.paint(mark, y: 985, on: isNight ? land(on: scene.paper) : canvas.paper, isNight: isNight)
            }
            if !isBare { paintWater(of: scene, on: stage, tone: isNight ? 0.75 : 1.05) }
            if scene.hasBirds, !isBare {
                let birds = InkScene.birds
                if isNight { stage.paintVeil(x: birds.midX, y: birds.midY, radiusX: 190, radiusY: 80, amount: 0.35) }
                let isFlock = scene.walk.talkMinutes > 30
                (isFlock ? stage.paintMurmur : stage.paintBirds)(
                    min(scene.walk.talkMinutes, 80), birds.midX, birds.midY, isFlock ? 0.45 : 0.9, EmakiRandom(scene.seed))
            }
            stage.paintPilgrim(x: 868, y: 1392, height: 150, facing: -1)
        }
        fadeOut(canvas, into: bare(scene.paper))
        return canvas.image()
    }

    private static func paintHills(of scene: InkScene, on stage: EmakiStage) {
        let snow = scene.dayOfYear > 335 || scene.dayOfYear < 60 ? 0.6 : 0, ground = stage.ground, turn = Double(scene.seed % 89) * 1.7
        for (x, width, height, base, tone, sharp) in [
            (180.0, 340.0, 190.0, 800.0, 0.4, 1.3), (850, 360, 240, 804, 0.44, 1.7), (500, 420, 90, 850, 0.5, 0.5)
        ] {
            stage.canvas.paintRidge(EmakiRidge(
                x: x, width: width, height: height, base: base, seed: turn + x * 0.031, tone: tone, pigment: ground.land, foot: ground.foot,
                snow: sharp > 1 ? snow : 0, sharp: sharp))
        }
    }

    private static func paintWater(of scene: InkScene, on stage: EmakiStage, tone: Double) {
        let walk = scene.walk
        guard scene.hasWater else {
            // Only the way they went.
            let steps = scene.trail
            let water = stage.ground.water
            stage.ground.water = EmakiPigment.ochre.blended(.slate, 0.4)
            stage.paintFlow(steps, tone: 0.8)
            stage.ground.water = water
            return
        }
        let place = scene.water, tilt = place.tilt
        guard walk.isLoop else {
            stage.paintLake(walk, x: place.x, y: place.y, width: place.width, tilt: tilt, depth: scene.visits < 3 ? 0.55 : 0.85, tone: tone)
            return
        }
        let lake = scene.visits < 3
            ? stage.paintLake(walk, x: place.x, y: place.y, width: place.width, tilt: tilt, depth: 0.55, tone: tone)
            : stage.paintReturningLake(walk, x: place.x, y: place.y, width: place.width, tilt: tilt, visits: scene.visits, tone: tone)
        if walk.sitMinutes >= 5, scene.visits < 108 { stage.paintMoon(in: lake, scale: 660 / 760) }
    }

    /// The page goes on below as bare paper, with words on it.
    private static func fadeOut(_ canvas: EmakiCanvas, into paper: EmakiPigment) {
        let noise = EmakiNoise.shared
        canvas.rows(1330..<EmakiCanvas.height) { row in
            let y = Double(row)
            for column in 0..<EmakiCanvas.width {
                let ragged = (noise.fractal(Double(column) * 0.004, y * 0.012, 3) - 0.5) * 90 * (1 - EmakiMath.smoothstep(1440, 1490, y))
                canvas.lift(row * EmakiCanvas.width + column, EmakiMath.smoothstep(1405, 1492, y + ragged), paper)
            }
        }
    }

    /// The same colors as the paper behind the words.
    private static func bare(_ paper: InkPaper) -> EmakiPigment {
        switch paper {
        case .light: Self.paper
        case .dark: EmakiPigment(0.18, 0.25, 0.31)
        case .constellation: EmakiPigment(0.12, 0.16, 0.3)
        }
    }
}
