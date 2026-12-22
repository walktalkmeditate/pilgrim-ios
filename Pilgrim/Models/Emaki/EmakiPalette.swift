import Foundation

extension SIMD3 where Scalar == Double {
    static let sumi = EmakiPigment(1.0, 0.97, 0.9)
    static let indigo = EmakiPigment(1.35, 0.88, 0.5)
    static let rust = EmakiPigment(0.3, 0.92, 1.35)
    static let moss = EmakiPigment(0.98, 0.58, 1.05)
    static let rose = EmakiPigment(0.1, 0.72, 0.46)
    static let ochre = EmakiPigment(0.16, 0.48, 1.25)
    static let slate = EmakiPigment(1.12, 0.92, 0.7)
    static let plum = EmakiPigment(0.7, 1.05, 0.62)
    static let mizu = EmakiPigment(1.05, 0.42, 0.36)
    static let matsu = EmakiPigment(1.12, 0.58, 0.86)

    func blended(_ other: EmakiPigment, _ amount: Double) -> EmakiPigment { EmakiMath.mix(self, other, amount) }
}

/// The pigments the time of year grinds for land, water and air.
struct EmakiGround {
    var land, foot, water, leaf, air, high: EmakiPigment

    static let winter = EmakiGround(
        land: .indigo.blended(.sumi, 0.15), foot: .slate, water: .indigo, leaf: .indigo, air: .plum, high: .indigo)
    static let spring = EmakiGround(
        land: .sumi.blended(.moss, 0.45), foot: .moss, water: .mizu, leaf: .sumi.blended(.moss, 0.4), air: .rose, high: .mizu)
    static let summer = EmakiGround(
        land: .matsu.blended(.sumi, 0.22), foot: .mizu.blended(.moss, 0.5), water: .mizu.blended(.indigo, 0.4),
        leaf: .matsu.blended(.sumi, 0.3), air: .ochre.blended(.rust, 0.25), high: .indigo.blended(.mizu, 0.45))
    static let fall = EmakiGround(
        land: .indigo.blended(.sumi, 0.25), foot: .rust, water: .indigo.blended(.slate, 0.4),
        leaf: .sumi.blended(.rust, 0.3), air: .rust.blended(.rose, 0.3), high: .slate.blended(.indigo, 0.5))

    private static let year: [(Double, EmakiGround)] = [
        (-15, winter), (40, winter), (105, spring), (150, spring), (185, summer),
        (235, summer), (285, fall), (318, fall), (350, winter), (400, winter)
    ]

    /// `day` is the northern day of the year; southern walks arrive already shifted.
    static func on(day: Double) -> EmakiGround {
        let (a, b, t) = EmakiKeys.between(year, day)
        return EmakiGround(
            land: a.land.blended(b.land, t), foot: a.foot.blended(b.foot, t), water: a.water.blended(b.water, t),
            leaf: a.leaf.blended(b.leaf, t), air: a.air.blended(b.air, t), high: a.high.blended(b.high, t))
    }
}

/// The sky at the sun's true height while walking.
struct EmakiLight {
    var high, low: EmakiPigment
    var density, reach, glow, stars: Double

    private static let heights: [(Double, EmakiLight)] = [
        (-24, EmakiLight(high: .indigo, low: .plum, density: 1.95, reach: 0.66, glow: 0.1, stars: 1)),
        (-13, EmakiLight(high: .indigo, low: .plum, density: 1.55, reach: 0.6, glow: 0.38, stars: 0.75)),
        (-6, EmakiLight(high: .indigo.blended(.plum, 0.25), low: .rose.blended(.plum, 0.25), density: 1.02, reach: 0.5, glow: 0.52, stars: 0.2)),
        (-1, EmakiLight(high: .slate, low: .rose.blended(.rust, 0.35), density: 0.6, reach: 0.42, glow: 0.62, stars: 0)),
        (5, EmakiLight(high: .slate.blended(.mizu, 0.4), low: .rust.blended(.ochre, 0.55), density: 0.44, reach: 0.38, glow: 0.56, stars: 0)),
        (14, EmakiLight(high: .mizu.blended(.indigo, 0.4), low: .ochre, density: 0.46, reach: 0.38, glow: 0.42, stars: 0)),
        (40, EmakiLight(high: .indigo.blended(.mizu, 0.5), low: .ochre, density: 0.62, reach: 0.42, glow: 0.14, stars: 0)),
        (80, EmakiLight(high: .indigo.blended(.mizu, 0.4), low: .mizu, density: 0.72, reach: 0.44, glow: 0.1, stars: 0))
    ]

    static func at(sun: Double) -> EmakiLight {
        let (a, b, t) = EmakiKeys.between(heights, sun)
        return EmakiLight(
            high: a.high.blended(b.high, t), low: a.low.blended(b.low, t), density: EmakiMath.mix(a.density, b.density, t),
            reach: EmakiMath.mix(a.reach, b.reach, t), glow: EmakiMath.mix(a.glow, b.glow, t), stars: EmakiMath.mix(a.stars, b.stars, t))
    }
}

enum EmakiKeys {
    static func between<Value>(_ keys: [(Double, Value)], _ x: Double) -> (Value, Value, Double) {
        var index = 0
        while index < keys.count - 2, x > keys[index + 1].0 { index += 1 }
        let (from, a) = keys[index], (to, b) = keys[index + 1]
        return (a, b, EmakiMath.clamp((x - from) / (to - from)))
    }
}

enum EmakiInk {
    /// Takes the gray out of a mixed pigment so it stays luminous when washed on.
    static func clean(_ pigment: EmakiPigment, _ keep: Double = 0.7) -> EmakiPigment {
        let raised = pigment - pigment.min() * keep
        let peak = raised.max() == 0 ? 1 : raised.max()
        var result = raised / peak * 1.05
        for channel in 0..<3 { result[channel] = EmakiMath.clamp(result[channel], 0.04, 1.3) }
        return result
    }

    /// The pigment that would leave this photo color on paper. Channels are 0...255.
    static func matching(red: Double, green: Double, blue: Double) -> EmakiPigment {
        func absorbed(_ value: Double, _ paper: Double) -> Double { -log(EmakiMath.clamp(value / paper, 0.06, 0.97)) }
        let raw = EmakiPigment(absorbed(red, 245), absorbed(green, 238), absorbed(blue, 226))
        return clean(raw / raw.max(), 0.8)
    }
}
