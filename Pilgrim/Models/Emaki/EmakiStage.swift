import Foundation

/// How a scene wants its page prepared, in fractions of the page.
struct EmakiSetting {
    var horizon: Double
    var isLeft: Bool?
    var skyDensity = 1.0, glow = 1.0, stars = 1.0, gray = 0.0
    var skyReach: Double?
    var glowHeight: Double?
    var moonX: Double?
    var moonY = 0.15, moonRadius = 0.085
    var paleMoon = false
    /// Paper only. Where a sheet is part of a longer painting its sky is painted by whoever knows the whole.
    var isBare = false
    /// Replaces the season's land, foot and water where a scene has its own.
    var land, foot, water: EmakiPigment?
}

/// One painting under way: the sheet, its pigments, its stream of chance and
/// where the walker stands. Scenes paint onto it from back to front.
final class EmakiStage {
    static let starlight = EmakiPigment(0.99, 0.97, 0.9)

    let month: EmakiMonth
    let canvas: EmakiCanvas
    var ground: EmakiGround
    let marks: EmakiMarks
    let moon: EmakiMoonDisc
    let horizon: Double
    let isLeft: Bool
    /// Trees lean this much when any walk of the month was windy.
    let lean: Double
    /// The stream of chance that everything painted now draws from.
    private(set) var r: EmakiRandom
    /// Set by whoever paints the pilgrim; rule-breaking finishes keep the red hat.
    var pilgrim: (x: Double, y: Double, reach: Double)?
    /// Where still water shows the moon again.
    var reflectionY: Double?

    init?(month: EmakiMonth, setting original: EmakiSetting) {
        var setting = original
        if month.rule == .eclipse {
            setting.skyDensity = 0.1
            setting.glow = 0.1
            setting.stars = 0
        }
        let r = EmakiRandom(month.id * 7919)
        let light = EmakiLight.at(sun: month.sunElevation)
        var ground = EmakiGround.on(day: month.dayOfYear)
        let day = EmakiMath.smoothstep(-12, -2, month.sunElevation)
        let isLeft = setting.isLeft ?? (r() < 0.5)
        var low = light.low.blended(ground.air, 0.5 * day + 0.1)
        if let turning = month.turningPigment { low = low.blended(EmakiPigment(turning), 0.65) }
        low = EmakiInk.clean(low)
        let high = light.high.blended(ground.high, 0.45 * day).blended(.slate, setting.gray)
        ground.land = setting.land ?? ground.land
        ground.foot = setting.foot ?? ground.foot
        ground.water = setting.water ?? ground.water
        let warmth = EmakiMath.clamp((month.temperature - 5) / 25)
        let paper = EmakiPigment(0.945, 0.942, 0.92).blended(EmakiPigment(0.965, 0.936, 0.882), warmth)
        let sky = EmakiSky(
            high: high, low: low, density: light.density * setting.skyDensity * (month.winterSolstice ? 1.18 : 1),
            reach: setting.skyReach ?? light.reach * setting.horizon / 0.475,
            glow: light.glow * setting.glow, glowHeight: setting.glowHeight ?? setting.horizon * 0.5)
        let moonX = setting.moonX ?? (isLeft ? EmakiMath.mix(0.22, 0.34, r()) : EmakiMath.mix(0.66, 0.78, r()))
        let isTinted = month.sunElevation > -8 && !setting.paleMoon
        let moon = EmakiMoonDisc(
            x: moonX, y: setting.moonY, radius: setting.moonRadius * (month.supermoon ? 1.2 : 1),
            tint: isTinted ? low.blended(.ochre, 0.35) : nil)
        if let element = month.element {
            let tint: EmakiPigment = switch element {
            case .fire: .rust
            case .earth: .ochre
            case .air: .mizu
            case .water: .indigo
            }
            ground.land = ground.land.blended(tint, 0.16)
            ground.foot = ground.foot.blended(tint, 0.16)
            ground.leaf = ground.leaf.blended(tint, 0.16)
        }
        guard let canvas = EmakiCanvas(paper: paper) else { return nil }
        canvas.damp = EmakiMath.mix(0.92, 1.12, EmakiMath.clamp((month.humidity - 40) / 50))
        self.month = month
        marks = EmakiMarks(month.walks)
        self.canvas = canvas
        self.ground = ground
        self.moon = moon
        self.r = r
        self.isLeft = isLeft
        horizon = setting.horizon
        let isWindy = month.walks.contains { $0.condition == .wind }
        lean = isWindy ? (isLeft ? 0.35 : -0.35) : 0
        if setting.isBare { return }
        canvas.paintSky(sky, moon: moon)
        if light.stars > 0 { paintStars(light.stars * setting.stars) }
        paintSign()
    }

    /// Everything in here draws from a stream of its own, so what comes after stays where it is when this changes.
    func apart<Result>(_ stream: Int, _ paint: () -> Result) -> Result {
        let before = r
        r = chance(stream)
        defer { r = before }
        return paint()
    }

    private func isNearMoon(_ x: Double, _ y: Double, _ radii: Double) -> Bool {
        let dx = x - moon.x * EmakiCanvas.w, dy = y - moon.y * EmakiCanvas.h
        return (dx * dx + dy * dy).squareRoot() < moon.radius * EmakiCanvas.w * radii
    }

    private func paintStars(_ amount: Double) {
        var count = 0.0
        while count < 230 * amount {
            count += 1
            let x = r() * EmakiCanvas.w, y = pow(r(), 1.5) * EmakiCanvas.h * 0.36, radius = 0.5 + r() * r() * r() * 2.6
            if isNearMoon(x, y, 1.5) { continue }
            canvas.paintDot(x: x, y: y, radius: radius, amount: 0.35 + r() * 0.6, color: Self.starlight)
        }
        guard month.meteors else { return }
        for _ in 0..<5 {
            let x = r() * EmakiCanvas.w, y = r() * EmakiCanvas.h * 0.22, length = 60 + r() * 130
            if isNearMoon(x, y, 2) { continue }
            var k = 0.0
            while k < length {
                let left = 1 - k / length
                canvas.paintDot(
                    x: x - k * 0.86, y: y + k * 0.5, radius: 0.3 + 1.1 * left * 0.8,
                    amount: 0.55 * pow(left, 1.5), color: Self.starlight)
                k += 0.5
            }
        }
    }

    /// The full moon's zodiac sign, as unlabeled stars in a night sky.
    private func paintSign() {
        guard let sign = month.sign, month.sunElevation <= -6 else { return }
        let side: Double = isLeft ? 1 : -1, x0 = 0.5 + side * 0.19, y0 = min(0.09, horizon * 0.2), size = 0.22
        for (index, star) in sign.stars.enumerated() {
            let x = (x0 + (star.x - 0.5) * size * 1.5) * EmakiCanvas.w, y = (y0 + star.y * size * 0.62) * EmakiCanvas.h
            canvas.paintDot(x: x, y: y, radius: 6, amount: 0.16, color: EmakiPigment(0.8, 0.88, 0.99))
            canvas.paintDot(x: x, y: y, radius: 2.1 + Double(index % 3) * 0.5, amount: 0.95, color: EmakiPigment(0.99, 0.98, 0.93))
        }
    }
}
