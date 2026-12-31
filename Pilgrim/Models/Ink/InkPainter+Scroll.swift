import CoreGraphics
import Foundation

/// One scene of the scroll in one light, without the walker. It knows nothing of anybody's walks, because everyone can see a locked screen.
struct InkScrollScene: Equatable, Sendable {
    static let tall = 431, horizon = 205.0

    var kind: InkTile.Kind
    /// The clearing before anybody has found it.
    var isMisty = false
    var paper: InkPaper
    var light: InkHomeLight
    var dayOfYear: Double
    var moon: InkToday.Moon

    var today: InkToday {
        InkToday(
            paper: paper, mode: .wander, room: .init(stand: Self.horizon + 400, foot: 2174, clock: 0), dayOfYear: dayOfYear, sunElevation: light.sun, moon: moon, water: nil,
            marks: [], landHeight: 0, passes: [])
    }
}

extension InkPainter {
    /// Slow enough that callers must stay off the main thread.
    static func paint(_ scene: InkScrollScene) -> CGImage? {
        guard let stage = stage() else { return nil }
        let today = scene.today, canvas = stage.canvas, isDark = today.paper != .light, isNight = isDark || today.night > 0.5, land = ground(of: today)
        let light = isNight ? nightWater : land, number = Double(InkTile.Kind.allCases.firstIndex(of: scene.kind) ?? 0)
        canvas.paper = paper
        canvas.damp = 1
        canvas.isWindow = true
        canvas.fill(paper)
        stage.ground = .on(day: today.dayOfYear)
        canvas.paintSky(of: today)
        paintRange(number, snow: today.hasSnow ? 0.75 : 0, isLow: isDark, on: stage)
        canvas.darken(today)
        paintThings(of: scene, on: stage, land: land, light: light, isNight: isNight)
        stage.veiled(isNight ? nightTrail : land) { paintTrail(of: scene, night: today.night, on: stage, tone: isNight ? 0.5 : 0.8) }
        stage.veiled(light) {
            if scene.kind == .home { stage.paintHouse(x: 200, y: 308, height: 118, isNight: isNight) }
            if scene.kind == .gate { stage.paintGate(x: Double(InkTile.gate), y: 362, height: 190, tone: 0.95) }
        }
        canvas.paintMist(around: scene, number, into: land)
        return canvas.image()?.cropping(to: CGRect(x: 0, y: 0, width: EmakiCanvas.width, height: InkScrollScene.tall))
    }

    /// Other mountains in every scene. On dark paper all that is within the moon stays as light as it is, so there they are low beneath it.
    private static func paintRange(_ number: Double, snow: Double, isLow: Bool, on stage: EmakiStage) {
        let far = InkScrollScene.horizon, n = number
        for (x, width, height, down, seed, tone, sharp) in [
            (120 + n * 47, 330.0, 105 + n * 7, 8.0, 8.7 + n * 3.1, 0.34, 1.3), (880 - n * 40, 360, isLow ? 34 : 118 - n * 7, 10, 2.1 + n * 2.3, 0.38, 1.7),
            (500 + n * 20, 300, 54, 12, 5.4 + n, 0.36, 1.3)
        ] {
            paintRidge(x, width, height, base: far + down, seed: seed, tone: tone, sharp: sharp, mist: 1.2, snow: snow, on: stage)
        }
        for (x, height, down, seed) in [(40 + n * 50, 78.0, 44.0, 21.3 + n * 4), (960 - n * 45, 70, 50, 33.7 + n * 5)] {
            paintRidge(x, 330, height, base: far + down, seed: seed, tone: 0.62, snow: snow * 0.6, on: stage)
        }
    }

    /// What stands behind the trail.
    private static func paintThings(of scene: InkScrollScene, on stage: EmakiStage, land: EmakiPigment, light: EmakiPigment, isNight: Bool) {
        func mark(_ kind: InkTrace.Kind, _ x: Double, _ y: Double, _ height: Double, _ seed: Int) {
            let mark = InkPage.Mark(x: x, base: 0, height: height, trace: InkTrace(kind: kind), dayOfYear: scene.dayOfYear, seed: seed)
            stage.veiled(light) { stage.paint(mark, y: y, on: land, isNight: isNight) }
        }
        func tree(_ pigment: EmakiPigment, _ x: Double, _ height: Double, _ seed: Int) {
            stage.veiled(light) { stage.paintBlossom(x: x, y: 320, height: height, EmakiRandom(seed), pigment: pigment) }
        }
        switch scene.kind {
        case .home: mark(.pines, 720, 306, 170, 12)
        case .water:
            stage.veiled(light) { stage.paintLake(InkSitting.still(), x: 640, y: 292, width: 470, tilt: 0.13, depth: 0.55, tone: isNight ? 0.75 : 0.95) }
            tree(leaves(on: scene.dayOfYear), 232, 135, 31)
        case .tree: tree(leaves(on: scene.dayOfYear), 330, 160, 7)
        case .pines: mark(.pines, 330, 312, 180, 41)
        case .lantern: mark(.lantern, 850, 334, 165, 5)
        case .gate: mark(.pines, 210, 312, 160, 41)
        case .clearing: tree(.rose, 730, 165, 31)
        }
    }

    /// Blossoms, summer green, autumn red, and in winter a camellia.
    static func leaves(on day: Double) -> EmakiPigment {
        switch day {
        case 60..<130: .blossomPink
        case 130..<258: EmakiPigment(0.78, 0.36, 0.86)
        case 258..<290: EmakiPigment(0.14, 0.44, 1.2)
        default: .leafRed
        }
    }

    private static func paintTrail(of scene: InkScrollScene, night: Double, on stage: EmakiStage, tone: Double) {
        let (water, bank) = (stage.ground.water, stage.ground.land)
        stage.ground.water = EmakiPigment.ochre.blended(.slate, EmakiMath.mix(0.4, 0.7, night))
        stage.ground.land = EmakiGround.on(day: 300).land
        stage.paintFlow(stride(from: scene.kind == .home ? 205.0 : -30, through: 1030, by: 7).map { x in
            let wide = scene.kind == .home ? EmakiMath.mix(3, 7.5, EmakiMath.smoothstep(205, 420, x)) : 7.5
            return EmakiRiverPoint(x: x, y: InkTile.trail(at: x, scene.kind), halfWidth: wide * (0.85 + 0.3 * EmakiNoise.shared(x * 0.012, 4)))
        }, tone: tone)
        (stage.ground.water, stage.ground.land) = (water, bank)
    }
}

extension EmakiCanvas {
    /// Bands of mist divide the scenes, as in an old scroll, so that one can follow another without a seam.
    fileprivate func paintMist(around scene: InkScrollScene, _ number: Double, into land: EmakiPigment) {
        let noise = EmakiNoise.shared, far = InkScrollScene.horizon
        rows(0..<InkScrollScene.tall) { row in
            let y = Double(row), below = EmakiMath.smoothstep(far - 165, far - 85, y)
            for column in 0..<Self.width {
                let x = Double(column), wave = (noise.fractal(x * 0.004 + number, y * 0.02) - 0.5) * 150
                var amount = 0.97 * below * (1 - EmakiMath.smoothstep(10, 105, min(x, Self.w - x) + min(0, wave)))
                if scene.isMisty {
                    let reach = hypot((x - 730) / 380, (y - 255) / 150) + wave / 600
                    amount = max(amount, 0.95 * (1 - EmakiMath.smoothstep(0.72, 1.2, reach)))
                }
                if amount > 0 { self.lift(row * Self.width + column, amount, land) }
            }
            // The sky ends on the right as it begins on the left.
            var edge = EmakiPigment(0, 0, 0)
            for column in 0..<8 { for channel in 0..<3 { edge[channel] += Double(self.pixels[(row * Self.width + column) * 3 + channel]) / 8 } }
            for column in 900..<Self.width { self.lift(row * Self.width + column, EmakiMath.smoothstep(900, 996, Double(column)), edge) }
        }
    }
}
