import CoreGraphics
import Foundation

/// Path's painting. It is taller than a sheet, so it is painted in windows, as the land is.
extension InkPainter {
    /// Slow enough that callers must stay off the main thread. The last window ends in nothing, and the land shows through.
    static func paint(_ today: InkToday, window: Int) -> CGImage? {
        guard let stage = stage() else { return nil }
        let canvas = stage.canvas, isDark = today.paper != .light, land = ground(of: today)
        canvas.paper = paper
        canvas.damp = 1
        canvas.isWindow = true
        canvas.top = Double(window) * EmakiCanvas.h
        canvas.fill(paper)
        stage.ground = .on(day: today.dayOfYear)
        canvas.paintSky(of: today)
        paintMountains(of: today, on: stage)
        canvas.paintWeather(of: today, into: isDark ? nightWater : land)
        canvas.darken(today)
        if today.weather == .rain { paintRain(of: today, on: stage) }
        if today.weather == .snow { canvas.paintFlakes(of: today) }
        stage.veiled(isDark ? nightWater : land) { paintWater(of: today, on: stage, tone: isDark ? 0.75 : 0.95) }
        stage.veiled(land) { paintLowLand(of: today, on: stage) }
        stage.veiled(isDark ? nightTrail : land) { paintTrail(of: today, on: stage, tone: isDark ? 0.45 : 0.75) }
        canvas.quiet(today, into: land)
        paintMarks(of: today, on: stage, land: land)
        paintMode(of: today, on: stage, land: land, light: isDark ? nightWater : land)
        guard let image = canvas.image() else { return nil }
        return today.end < canvas.top + EmakiCanvas.h ? fade(image, from: today.room.foot - canvas.top, to: today.end - canvas.top) : image
    }

    /// What the land looks like here with nothing on it.
    static func ground(of today: InkToday) -> EmakiPigment {
        guard today.paper == .light else { return land(on: today.paper) }
        var color = paper
        for channel in 0..<3 { color[channel] *= exp(-EmakiCanvas.dusk * today.night * EmakiPigment.indigo[channel]) }
        return color
    }

    // MARK: - The land

    static func paintRidge(
        _ x: Double, _ width: Double, _ height: Double, base: Double, seed: Double, tone: Double, sharp: Double = 1.3, mist: Double = 1,
        snow: Double = 0, on stage: EmakiStage
    ) {
        let y = base - stage.canvas.top
        guard y - height * 1.5 < EmakiCanvas.h, y + height * 0.6 + 40 > 0 else { return }
        stage.canvas.paintRidge(EmakiRidge(
            x: x, width: width, height: height, base: y, seed: seed, tone: tone, pigment: stage.ground.land, foot: stage.ground.foot, snow: snow,
            sharp: sharp, mist: mist))
    }

    static func paintMountains(of today: InkToday, on stage: EmakiStage) {
        let far = today.horizon, k = today.scale, snow = today.hasSnow ? 0.75 : 0
        for (x, width, height, down, seed, tone, sharp) in [
            (120.0, 330.0, 250.0, 10.0, 8.7, 0.34, 1.3), (860, 360, 330, 14, 2.1, 0.38, 1.7), (480, 300, 130, 16, 5.4, 0.36, 1.3)
        ] {
            paintRidge(x, width, height * k, base: far + down, seed: seed, tone: tone, sharp: sharp, mist: 1.2, snow: snow, on: stage)
        }
        for (x, height, down, seed) in [(20.0, 250.0, 90.0, 21.3), (1000, 210, 96, 33.7)] {
            paintRidge(x, 330, height * k, base: far + down, seed: seed, tone: 0.66, snow: snow * 0.6, on: stage)
        }
        paintRidge(300, 300, 80, base: far + 130, seed: 47.3, tone: 0.6, sharp: 0.5, on: stage)
        paintRidge(760, 330, 70, base: far + 140, seed: 57.3, tone: 0.6, sharp: 0.5, on: stage)
    }

    /// Something to pass on the way to the Journal, and quiet enough for the choices to stand on.
    private static func paintLowLand(of today: InkToday, on stage: EmakiStage) {
        let snow = today.hasSnow ? 0.38 : 0
        for (x, width, height, down) in [
            (960.0, 380.0, 90.0, 196.0), (40, 400, 100, 346), (900, 420, 110, 516), (150, 420, 80, 686), (800, 420, 80, 836)
        ] where today.room.stand + down < today.end {
            paintRidge(
                x, width, height, base: today.room.stand + down, seed: x * 0.01 + down * 0.003, tone: 0.3, sharp: 0.45, mist: 1.05, snow: snow, on: stage)
        }
    }

    private static func paintTrail(of today: InkToday, on stage: EmakiStage, tone: Double) {
        let top = stage.canvas.top, from = max(today.trailStart, top - 120), to = min(today.end + 60, top + EmakiCanvas.h + 120)
        guard to > from else { return }
        let (water, bank) = (stage.ground.water, stage.ground.land)
        stage.ground.water = EmakiPigment.ochre.blended(.slate, EmakiMath.mix(0.4, 0.7, today.night))
        stage.ground.land = EmakiGround.on(day: 300).land
        // The same steps in every window.
        let steps = stride(from: Int((from / 6).rounded(.up)), through: Int(to / 6), by: 1).map { step -> EmakiRiverPoint in
            let y = Double(step) * 6
            return EmakiRiverPoint(x: today.trail(at: y), y: y - top, halfWidth: today.trailHalfWidth(at: y))
        }
        stage.paintFlow(steps, tone: tone)
        (stage.ground.water, stage.ground.land) = (water, bank)
    }

    // MARK: - What the moon has so far

    private static func paintWater(of today: InkToday, on stage: EmakiStage, tone: Double) {
        guard let walk = today.water else { return }
        let place = today.waterPlace, y = place.y - stage.canvas.top
        guard y > -150, y < EmakiCanvas.h + 150 else { return }
        stage.paintLake(walk, x: place.x, y: y, width: place.width, tilt: place.tilt, depth: 0.5, tone: tone)
    }

    private static func paintMarks(of today: InkToday, on stage: EmakiStage, land: EmakiPigment) {
        let isDark = today.paper != .light || today.night > 0.5
        for (mark, place) in zip(today.marks, InkToday.spots) {
            let y = today.room.stand + place.down - stage.canvas.top
            guard y > -60, y - place.height * 1.6 < EmakiCanvas.h else { continue }
            let mark = InkPage.Mark(x: place.x, base: 0, height: place.height, trace: mark.trace, dayOfYear: today.dayOfYear, seed: mark.seed)
            stage.veiled(isDark ? nightWater : land) { stage.paint(mark, y: y, on: land, isNight: isDark) }
        }
    }

    // MARK: - The choice

    private static func paintMode(of today: InkToday, on stage: EmakiStage, land: EmakiPigment, light: EmakiPigment) {
        let top = stage.canvas.top, stand = today.room.stand
        switch today.mode {
        case .wander: break
        case .honor:
            // A gate, and someone who went through it before.
            let gate = stand - 205, ahead = stand - 172
            guard ahead - top > -40, gate - 400 - top < EmakiCanvas.h else { return }
            stage.veiled(light) {
                stage.paintGate(x: today.trail(at: gate - 6), y: gate - top, height: 300, tone: 0.95)
                stage.paintPilgrim(x: today.trail(at: ahead) + 4, y: ahead - top, height: 84, facing: 1)
            }
        case .seek:
            let tree = stand - 262
            if tree - 420 - top < EmakiCanvas.h, tree - top > -60 {
                stage.veiled(light) { stage.paintBlossom(x: 590, y: tree - top, height: 250, EmakiRandom(31), pigment: .rose) }
            }
            stage.canvas.paintMist(around: stand - 252, into: land)
        }
    }

    // MARK: - The weather that stayed

    /// Far away and slanting, where the mountains stand.
    private static func paintRain(of today: InkToday, on stage: EmakiStage) {
        let r = EmakiRandom(41), brush = stage.brush, top = stage.canvas.top, isDark = today.isDarkAbove
        for _ in 0..<420 {
            let x = r() * 1100 - 20, y = today.horizon * (0.18 + 0.9 * r()), length = 46 + r() * 90, thin = 0.7 + r() * 1.1
            guard y - top > -160, y - top < EmakiCanvas.h + 20 else { _ = r(); continue }
            brush.setAlpha(0.14 + r() * 0.3)
            brush.setLineWidth(thin)
            brush.setLineCap(.round)
            brush.move(to: CGPoint(x, y - top))
            brush.addLine(to: CGPoint(x - length * 0.2, y - top + length))
            brush.strokePath()
        }
        if isDark { stage.canvas.wipe(EmakiPigment(0.72, 0.78, 0.86), 0.7) } else { stage.canvas.press(.slate, 0.8, grain: 0.2) }
    }

    // MARK: - Over into the land

    private static func fade(_ image: CGImage, from: Double, to: Double) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // Slow at both ends, or the eye finds the line where it begins.
        let steps = (0...8).map { Double($0) / 8 }
        let colors = steps.map { CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1 - EmakiMath.smoothstep(0, 1, $0)) }
        guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: steps.map { CGFloat($0) }) else { return nil }
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(
            gradient, start: CGPoint(0, EmakiCanvas.h - from), end: CGPoint(0, EmakiCanvas.h - to), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        return context.makeImage()
    }
}

extension InkToday {
    var hasSnow: Bool { dayOfYear > 335 || dayOfYear < 60 || weather == .snow }
}

extension EmakiCanvas {
    /// How much darker the land is at night.
    fileprivate static let dusk = 0.62

    /// How dark the moon's own patches are. By day they would have the color of the sky, and one at its edge would look like a bite.
    static func patches(night: Double) -> Double { EmakiMath.mix(0.04, 0.085, night) }

    func paintSky(of today: InkToday) {
        let start = self.top, far = today.horizon
        let light = EmakiLight.at(sun: today.sunElevation), ground = EmakiGround.on(day: today.dayOfYear), noise = EmakiNoise.shared
        let day = EmakiMath.smoothstep(-12, -2, today.sunElevation), radius = today.moonRadius, moon = InkMoonDisc(today)
        let patches = Self.patches(night: today.night)
        let high = light.high.blended(ground.high, 0.45 * day), low = EmakiInk.clean(light.low.blended(ground.air, 0.5 * day + 0.1))
        rows(EmakiMath.span(-start, far * 1.25 - start, limit: Self.height)) { row in
            let y = Double(row) + start
            for column in 0..<Self.width {
                let x = Double(column), at = y / far + (noise.fractal(x * 0.0024, y * 0.0065) - 0.5) * 0.22
                let streak = 0.86 + 0.28 * noise(x * 0.005, y * 0.045)
                var wash = light.density * pow(1 - EmakiMath.smoothstep(0, 1.02, at), 1.25) * streak
                var glow = light.glow * 0.5 * exp(-pow((at - 0.8) / 0.16, 2))
                let away = moon.distance(x, y), halo = exp(-max(0, away - radius) / (radius * 1.1)) * 0.5 * today.moon.lit
                wash *= 1 - halo
                glow *= 1 - halo * 0.4
                let lit = moon.light(x, y)
                if lit > 0 {
                    wash = EmakiMath.mix(wash, 0.015 + EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.02 + 3, y * 0.02 + 9)) * patches, lit)
                    glow *= 1 - lit
                }
                self.ink(row * Self.width + column, wash, high)
                if glow > 0.002 { self.ink(row * Self.width + column, glow, low) }
            }
        }
        guard light.stars > 0 else { return }
        let r = EmakiRandom(5)
        for _ in 0..<Int(260 * light.stars) {
            let x = r() * Self.w, y = pow(r(), 1.4) * far * 0.8, size = 0.5 + r() * r() * r() * 2.6, amount = 0.35 + r() * 0.6
            if moon.distance(x, y) > radius * 1.4 { paintDot(x: x, y: y - start, radius: size, amount: amount, color: EmakiStage.starlight) }
        }
    }

    /// Night on the land, and the papers that are always read by moonlight. The moon and its sky keep more of their light.
    func darken(_ today: InkToday) {
        let start = top, noise = EmakiNoise.shared, far = today.horizon, moon = InkMoonDisc(today), radius = today.moonRadius
        if today.paper == .light {
            guard today.night > 0 else { return }
            rows(EmakiMath.span(far - 350 - start, Self.h, limit: Self.height)) { row in
                let y = Double(row) + start, depth = Self.dusk * today.night * EmakiMath.smoothstep(far - 350, far + 120, y)
                for column in 0..<Self.width {
                    self.ink(row * Self.width + column, depth * (0.85 + 0.3 * noise.fractal(Double(column) * 0.004, y * 0.012, 3)), .indigo)
                }
            }
            return
        }
        let shade = Self.shade(of: today.paper)
        rows(0..<Self.height) { row in
            let y = Double(row) + start, sky = 1 - EmakiMath.smoothstep(far * 0.72, far * 1.02, y)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let halo = 0.35 * today.moon.lit * exp(-max(0, moon.distance(x, y) - radius) / 160)
                let glow = max(halo, 0.88 * moon.light(x, y)), cloud = 0.7 + 0.2 * noise.fractal(x * 0.004, y * 0.012, 3)
                self.ink(index, cloud * (1 - glow) * (1 - 0.35 * sky), shade)
                self.ink(index, 0.62 * (1 - glow) * (1 - 0.6 * sky), .indigo)
            }
        }
        guard today.paper == .constellation else { return }
        let r = EmakiRandom(15)
        for _ in 0..<330 {
            let x = r() * Self.w, y = pow(r(), 1.2) * far, size = 0.5 + r() * r() * r() * 3, amount = 0.3 + r() * 0.65
            if moon.distance(x, y) > radius * 1.3 { paintDot(x: x, y: y - start, radius: size, amount: amount, color: EmakiPigment(0.93, 0.9, 1)) }
        }
    }

    /// Clouds for rain and snow, and mist that lies between the mountains.
    fileprivate func paintWeather(of today: InkToday, into land: EmakiPigment) {
        guard let weather = today.weather else { return }
        let start = top, far = today.horizon, noise = EmakiNoise.shared, moon = InkMoonDisc(today), isDark = today.isDarkAbove
        rows(EmakiMath.span(-start, far + 680 - start, limit: Self.height)) { row in
            let y = Double(row) + start
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                if weather == .mist {
                    let at = (y - far - 40 + (noise.fractal(x * 0.003, y * 0.008) - 0.5) * 300) / 210
                    self.lift(index, 0.82 * exp(-at * at) * (0.75 + 0.4 * noise.fractal(x * 0.004 + 7, y * 0.012, 3)), land)
                } else {
                    let cloud = EmakiMath.smoothstep(0.34, 0.62, noise.fractal(x * 0.0022 + 3, y * 0.006)) * (1 - EmakiMath.smoothstep(far * 0.75, far * 1.12, y))
                    let light = exp(-max(0, moon.distance(x, y) - today.moonRadius) / 90)
                    // By day clouds are darker than the sky, and at night there is none to see but where the moon is.
                    self.ink(index, cloud * (isDark ? 0.5 : 0.3) * (1 - 0.7 * light), .slate)
                }
            }
        }
    }

    /// Whole flakes that hang in the air of the picture. The falling ones come in front of them.
    fileprivate func paintFlakes(of today: InkToday) {
        let start = top, r = EmakiRandom(43), color = today.isDarkAbove ? EmakiPigment(0.95, 0.96, 1) : EmakiPigment(1, 1, 1)
        for _ in 0..<230 { paintDot(x: r() * Self.w, y: r() * (today.horizon + 160) - start, radius: 1.2 + r() * r() * 4, amount: 0.35 + r() * 0.5, color: color) }
    }

    /// The trail goes on behind the choices, in mist, so that it can be seen and they can be read.
    fileprivate func quiet(_ today: InkToday, into land: EmakiPigment) {
        let start = top, from = today.room.stand + 20, to = today.room.foot - 60, noise = EmakiNoise.shared
        rows(EmakiMath.span(from - start, to - start, limit: Self.height)) { row in
            let y = Double(row) + start, amount = 0.62 * EmakiMath.smoothstep(from, from + 90, y) * (1 - EmakiMath.smoothstep(to - 220, to, y))
            for column in 0..<Self.width {
                self.lift(row * Self.width + column, amount * (0.8 + 0.4 * noise.fractal(Double(column) * 0.004, y * 0.012, 3)), land)
            }
        }
    }

    fileprivate func paintMist(around middle: Double, into land: EmakiPigment) {
        let start = top, noise = EmakiNoise.shared
        rows(EmakiMath.span(middle - 300 - start, middle + 300 - start, limit: Self.height)) { row in
            let y = Double(row) + start
            for column in 0..<Self.width {
                let x = Double(column), at = y - middle + (noise.fractal(x * 0.004, y * 0.01) - 0.5) * 260
                let amount = 1.05 * exp(-pow(at / 125, 2)) * (0.86 + 0.2 * EmakiMath.smoothstep(100, 420, abs(x - 590)))
                self.lift(row * Self.width + column, EmakiMath.clamp(amount, 0, 0.96), land)
            }
        }
    }
}

/// Tonight's moon, with the part of it that the sun reaches.
private struct InkMoonDisc {
    let x, y, radius, edge: Double

    init(_ today: InkToday) {
        (x, y) = today.moonMiddle
        radius = today.moonRadius
        side = today.moon.isRightSide ? 1 : -1
        edge = 2 * today.moon.lit - 1
        isHidden = today.moon.isHidden
    }

    private let side: Double
    private let isHidden: Bool

    func distance(_ x: Double, _ y: Double) -> Double { ((x - self.x) * (x - self.x) + (y - self.y) * (y - self.y)).squareRoot() }

    /// 1 on the lit part, with a soft line between light and shadow.
    func light(_ x: Double, _ y: Double) -> Double {
        let away = distance(x, y)
        guard away < radius + 3, !isHidden else { return 0 }
        let noise = EmakiNoise.shared, ragged = noise(x * 0.05, y * 0.05) - 0.5, down = y - self.y
        let half = max(0, radius * radius - down * down).squareRoot(), shadow = -half * edge + ragged * 3
        return (1 - EmakiMath.smoothstep(radius + ragged * 1.6 - 1.4, radius + ragged * 1.6 + 1.4, away))
            * EmakiMath.smoothstep(shadow - 5, shadow + 5, (x - self.x) * side)
    }
}
