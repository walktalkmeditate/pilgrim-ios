import CoreGraphics
import Foundation

/// The land of this moon for the home screen, in one light, without the moon and the walker. Plain values.
struct InkHomeScene: Equatable, Sendable {
    /// What stays the same in every size and light.
    struct Land: Codable, Equatable, Sendable {
        struct Mark: Codable, Equatable, Sendable {
            var trace: InkTrace
            var seed: Int
        }

        var dayOfYear: Double
        /// The largest water of this moon, or the still pond, and what its latest walk left.
        var water: EmakiMonth.Walk?
        var mark: Mark?

        /// Changes with anything that would change a picture.
        var key: String { EmakiShelf.key(self, brush: InkPainter.brush) ?? "none" }
    }

    var land: Land
    var size: InkHomeSize
    var paper: InkPaper
    var light: InkHomeLight

    /// For its sky and its hills, which are those of Path.
    var today: InkToday {
        InkToday(
            paper: paper, mode: .wander, room: .init(stand: size.horizon + 400, foot: 2174, clock: 0), dayOfYear: land.dayOfYear, sunElevation: light.sun,
            moon: .init(lit: 0, isRightSide: true, isHidden: true), water: nil, marks: [], landHeight: 0, passes: [])
    }
}

extension InkHomeScene.Land {
    /// The same water and the same mark as on Path. A moon without water is bare paper there, but here somebody wants to touch it.
    init(of roll: EmakiRoll, on land: InkLand, now: Date) {
        let today = InkToday(of: roll, on: land, paper: .light, mode: .wander, room: .init(stand: 1000, foot: 2174, clock: 0), now: now)
        self.init(dayOfYear: today.dayOfYear, water: today.water ?? InkSitting.still(), mark: today.marks.first.map { Mark(trace: $0.trace, seed: $0.seed) })
    }
}

extension InkHomeScene.Land {
    /// Where the moon lies on the lake in this size: the widest water. Nil on a stream, which is too narrow for it.
    func mirror(in size: InkHomeSize) -> [Double]? {
        guard let water, water.isLoop else { return nil }
        let shore = EmakiStage.shore(of: water.route, x: size.lake.x, y: size.lake.y, width: size.lake.width, tilt: size.lake.tilt)
        let place = InkSitting.widest(of: shore), lake = CGMutablePath()
        lake.addLines(between: shore)
        lake.closeSubpath()
        let largest = min(place.away * 0.6, size.lake.width * 0.11)
        // Its broken light reaches far down and to both sides, and none of it may lie on the land.
        func isWater(_ down: Double) -> Bool { [-0.7, 0, 0.7].allSatisfy { lake.contains(CGPoint(x: place.x + $0 * largest, y: down)) } }
        let reach = size.lake.width
        guard let bottom = stride(from: place.y, to: place.y + reach, by: 1).first(where: { !isWater($0) }),
              let top = stride(from: place.y, to: place.y - reach, by: -1).first(where: { !isWater($0) }), bottom > top else { return nil }
        let radius = min(largest, (bottom - top) * 0.92 / 3.2)
        return [place.x, top + (bottom - top) * 0.04 + radius * 0.66, radius]
    }
}

extension InkPainter {
    /// Slow enough that callers must stay off the main thread.
    static func paint(_ scene: InkHomeScene) -> CGImage? {
        let tall = Int(scene.size.tall)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let sheet = CGContext(
            data: nil, width: EmakiCanvas.width, height: tall, bitsPerComponent: 8, bytesPerRow: EmakiCanvas.width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        for window in 0...(tall - 1) / EmakiCanvas.height {
            guard let image = paint(scene, window: window) else { return nil }
            sheet.draw(image, in: CGRect(x: 0, y: tall - (window + 1) * EmakiCanvas.height, width: EmakiCanvas.width, height: EmakiCanvas.height))
        }
        return resized(sheet.makeImage(), to: scene.size.pixels)
    }

    private static func paint(_ scene: InkHomeScene, window: Int) -> CGImage? {
        guard let stage = stage() else { return nil }
        let today = scene.today, size = scene.size, canvas = stage.canvas, isDark = today.paper != .light, land = ground(of: today)
        let light = isDark || today.night > 0.5 ? nightWater : land, snow = today.hasSnow ? 0.75 : 0
        canvas.paper = paper
        canvas.damp = 1
        canvas.isWindow = true
        canvas.top = Double(window) * EmakiCanvas.h
        canvas.fill(paper)
        stage.ground = .on(day: today.dayOfYear)
        canvas.paintSky(of: today)
        for (x, width, height, down, seed, tone, sharp) in [
            (120.0, 330.0, 250.0, 10.0, 8.7, 0.34, 1.3), (900, 360, 300, 14, 2.1, 0.38, 1.7), (480, 300, 130, 16, 5.4, 0.36, 1.3)
        ] {
            paintRidge(x, width, height * size.hills, base: size.horizon + down, seed: seed, tone: tone, sharp: sharp, mist: 1.2, snow: snow, on: stage)
        }
        for (x, height, down, seed) in [(20.0, 230.0, 90.0, 21.3), (1000, 190, 96, 33.7)] {
            paintRidge(x, 330, height * size.hills, base: size.horizon + down * size.hills, seed: seed, tone: 0.66, snow: snow * 0.6, on: stage)
        }
        if size == .page {
            // Something to look at on the long way down.
            for (x, width, height, down, seed) in [(960.0, 420.0, 90.0, 560.0, 11.1), (60, 460, 100, 720, 4.2)] {
                paintRidge(x, width, height, base: size.horizon + down, seed: seed, tone: 0.3, sharp: 0.45, mist: 1.05, snow: snow * 0.5, on: stage)
            }
        }
        canvas.darken(today)
        let lake = size.lake.y - canvas.top
        if let water = scene.land.water, lake > -300, lake < EmakiCanvas.h + 300 {
            stage.veiled(light) {
                stage.paintLake(water, x: size.lake.x, y: lake, width: size.lake.width, tilt: size.lake.tilt, depth: 0.55, tone: isDark ? 0.75 : 0.95)
            }
        }
        stage.veiled(isDark ? nightTrail : land) { paintTrail(of: size, night: today.night, on: stage, tone: isDark ? 0.45 : 0.75) }
        if let mark = scene.land.mark {
            let place = InkPage.Mark(x: 900, base: 0, height: size.figure * 0.9, trace: mark.trace, dayOfYear: today.dayOfYear, seed: mark.seed)
            let y = lake + size.lake.width * size.lake.tilt * 0.72
            if y > -60, y - place.height * 1.6 < EmakiCanvas.h {
                stage.veiled(light) { stage.paint(place, y: y, on: land, isNight: isDark || today.night > 0.5) }
            }
        }
        return canvas.image()
    }

    private static func paintTrail(of size: InkHomeSize, night: Double, on stage: EmakiStage, tone: Double) {
        let (water, bank) = (stage.ground.water, stage.ground.land)
        stage.ground.water = EmakiPigment.ochre.blended(.slate, EmakiMath.mix(0.4, 0.7, night))
        stage.ground.land = EmakiGround.on(day: 300).land
        stage.paintFlow((0...120).map { step in
            let part = Double(step) / 120, place = size.trail(part)
            return EmakiRiverPoint(x: place.x, y: place.y - stage.canvas.top, halfWidth: EmakiMath.mix(2.5, size.trailWidth, part))
        }, tone: tone)
        (stage.ground.water, stage.ground.land) = (water, bank)
    }

    /// The whole moon with nothing behind it. The widget shows as much of it as is lit that night.
    static func wholeMoon() -> CGImage? {
        let radius = 100.0, middle = 105.0
        let disc = InkCutOut.image(.init(x0: 0, y0: 0, x1: middle * 2, y1: middle * 2)) { stage in
            // One picture for every hour, so as faint as by day.
            let canvas = stage.canvas, noise = EmakiNoise.shared, patches = EmakiCanvas.patches(night: 0)
            canvas.rows(0..<Int(middle * 2)) { row in
                for column in 0..<Int(middle * 2) {
                    let x = Double(column), y = Double(row), away = hypot(x - middle, y - middle), ragged = noise(x * 0.05, y * 0.05) - 0.5
                    let lit = 1 - EmakiMath.smoothstep(radius + ragged * 1.6 - 1.4, radius + ragged * 1.6 + 1.4, away)
                    guard lit > 0 else { continue }
                    let index = row * EmakiCanvas.width + column
                    canvas.lift(index, lit, paper)
                    canvas.ink(index, lit * (0.015 + EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.02 + 3, y * 0.02 + 9)) * patches), .indigo)
                }
            }
        }
        return disc
    }

    private static func resized(_ image: CGImage?, to width: Int) -> CGImage? {
        guard let image, image.width != width, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return image }
        let height = Int((Double(image.height) * Double(width) / Double(image.width)).rounded())
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
