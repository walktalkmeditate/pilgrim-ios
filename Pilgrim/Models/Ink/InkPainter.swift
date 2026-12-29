import CoreGraphics
import Foundation

/// Paints one page of the Journal with Emaki's brush. Slow enough that callers must stay off the main thread.
enum InkPainter {
    /// Raise this with any change that alters a page.
    static let brush = 1

    static let paper = EmakiPigment(0.953, 0.943, 0.913)
    /// Water at night holds more light than the land around it.
    static let nightWater = EmakiPigment(0.52, 0.6, 0.7)

    private static let nightTrail = EmakiPigment(0.52, 0.52, 0.48)

    /// Bare paper with a brush.
    static func stage() -> EmakiStage? { EmakiStage(month: blank, setting: bare) }

    static func paint(_ page: InkPage) -> CGImage? {
        guard let stage = stage() else { return nil }
        let canvas = stage.canvas
        canvas.paper = paper
        canvas.damp = 1
        canvas.isWindow = true
        canvas.top = -page.top
        canvas.fill(paper)
        for sky in page.skies { canvas.paintSky(sky, of: page) }
        for hill in page.hills {
            let ground = EmakiGround.on(day: hill.dayOfYear)
            canvas.paintRidge(EmakiRidge(
                x: hill.x, width: hill.width, height: hill.height, base: page.top - hill.base, seed: hill.seed, tone: hill.tone,
                pigment: ground.land, foot: ground.foot, snow: hill.snow, sharp: hill.sharp, mist: hill.mist))
        }
        if page.paper == .light {
            paintTrail(of: page, on: stage, tone: 0.8)
        } else {
            // Moonlight finds the trail before the land.
            canvas.dim(page)
            stage.veiled(nightTrail) { paintTrail(of: page, on: stage, tone: 0.45) }
        }
        paintDots(of: page, on: stage)
        let isNight = page.paper != .light
        for mark in page.marks {
            stage.ground = .on(day: mark.dayOfYear)
            stage.veiled(isNight ? nightWater : paper) { stage.paint(mark, y: page.top - mark.base, on: land(on: page.paper), isNight: isNight) }
        }
        for water in page.waters {
            stage.ground = .on(day: water.dayOfYear)
            if isNight {
                stage.veiled(nightWater) { paint(water, of: page, on: stage, tone: 0.7) }
            } else {
                paint(water, of: page, on: stage, tone: 1.1)
            }
        }
        for birds in page.birds {
            let y = page.top - birds.up, isFlock = birds.minutes > 30, r = EmakiRandom(birds.seed)
            if isNight { stage.veiled(nightWater) { stage.paintVeil(x: birds.x, y: y, radiusX: 110, radiusY: 44, amount: 0.4) } }
            (isFlock ? stage.paintMurmur : stage.paintBirds)(birds.minutes, birds.x, y, isFlock ? 0 : 0.2, r)
        }
        return canvas.image()
    }

    static func land(on paper: InkPaper) -> EmakiPigment {
        switch paper {
        case .light: Self.paper
        case .dark: EmakiPigment(0.2, 0.265, 0.33)
        case .constellation: EmakiPigment(0.135, 0.17, 0.31)
        }
    }

    private static func paint(_ water: InkPage.Water, of page: InkPage, on stage: EmakiStage, tone: Double) {
        let ys = water.walk.route.map { $0[1] }, xs = water.walk.route.map { $0[0] }
        let across = (xs.max() ?? 0) - (xs.min() ?? 0), down = (ys.max() ?? 0) - (ys.min() ?? 0)
        // A loop keeps the proportions it was walked in, a little flattened, as land is from a hill.
        let tilt = water.walk.isLoop ? EmakiMath.clamp(across > 0 ? down / across * 0.8 : 0.5, 0.2, 0.75) : 0.8
        let y = page.top - water.up
        guard water.walk.isLoop else {
            stage.paintLake(water.walk, x: water.x, y: y, width: water.width, tilt: tilt, depth: water.visits < 3 ? 0.5 : 0.8, tone: tone)
            return
        }
        // A third visit deepens it, and from the seventh on it begins to grow.
        let lake = water.visits < 3
            ? stage.paintLake(water.walk, x: water.x, y: y, width: water.width, tilt: tilt, depth: 0.5, tone: tone)
            : stage.paintReturningLake(water.walk, x: water.x, y: y, width: water.width, tilt: tilt, visits: water.visits, tone: tone)
        if water.isMirror, water.visits < 108 { stage.paintMoon(in: lake, scale: water.width / 760 * 1.25) }
    }

    private static func paintTrail(of page: InkPage, on stage: EmakiStage, tone: Double) {
        guard page.trailTo > page.trailFrom else { return }
        let water = stage.ground.water, bank = stage.ground.land, noise = EmakiNoise.shared
        stage.ground.water = EmakiPigment.ochre.blended(.slate, 0.4)
        stage.ground.land = EmakiGround.on(day: 300).land
        // The same steps on every page, or the line would bend differently on the two sides of an edge.
        let from = Int((page.trailFrom / 9).rounded(.up)), to = Int((page.trailTo / 9).rounded(.down))
        let steps = from <= to ? Array(from...to).reversed().map { step -> EmakiRiverPoint in
            let up = Double(step) * 9
            return EmakiRiverPoint(x: page.trail(at: up), y: page.top - up, halfWidth: 8.5 * (0.7 + 0.7 * noise(up * 0.012, 4)))
        } : []
        stage.paintFlow(steps, tone: tone)
        (stage.ground.water, stage.ground.land) = (water, bank)
    }

    private static func paintDots(of page: InkPage, on stage: EmakiStage) {
        let color = page.paper == .light ? EmakiPigment(0.16, 0.15, 0.15) : EmakiPigment(0.95, 0.91, 0.82)
        for up in page.dots { stage.canvas.paintDot(x: page.trail(at: up), y: page.top - up, radius: 6.5, amount: 0.95, color: color) }
    }

    private static let bare: EmakiSetting = {
        var setting = EmakiSetting(horizon: 0.3)
        setting.isBare = true
        return setting
    }()

    /// The stage wants a month, but everything that would come from it is in the page already.
    static let blank = EmakiMonth(
        id: 0, dayOfYear: 1, sunElevation: 12, temperature: 15, humidity: 60, visits: 0, returningWalk: nil, rule: nil,
        visitor: nil, visitorWalk: nil, meteors: false, supermoon: false, winterSolstice: false, turningPigment: nil,
        element: nil, sign: nil, tree: nil, walks: [], released: [], seats: nil, places: nil)
}
