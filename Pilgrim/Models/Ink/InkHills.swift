import Foundation

/// The hills of one moon, from back to front. They depend only on the moon and on how high it has grown, and are
/// counted from its foot, so a new walk adds hills above and leaves the others.
enum InkHills {
    static func of(_ moon: InkLand.Moon) -> [InkPage.Hill] {
        (moon.hasSky ? range(of: moon) : []) + low(of: moon)
    }

    /// The shoulder that carries the trail, and the mountains under the sky.
    private static func range(of moon: InkLand.Moon) -> [InkPage.Hill] {
        let isWinter = moon.dayOfYear > 335 || moon.dayOfYear < 60, snow = isWinter ? 0.7 : 0
        let shapes: [(x: Double, width: Double, height: Double, below: Double, tone: Double, sharp: Double)] = [
            (52, 380, 170, 60, 0.38, 1.5), (202, 300, 90, 165, 0.43, 0.5), (12, 430, 200, 300, 0.48, 1.2), (242, 330, 100, 395, 0.53, 0.6),
            (860, 350, 240, 520, 0.4, 1.3), (150, 360, 270, 526, 0.44, 1.7), (500, 300, 120, 534, 0.42, 1.3),
            (970, 300, 150, 600, 0.66, 1.3), (20, 300, 170, 610, 0.66, 1.3)
        ]
        return shapes.enumerated().map { index, shape in
            InkPage.Hill(
                x: moon.isMoonLeft ? 1000 - shape.x : shape.x, base: moon.top - shape.below, width: shape.width, height: shape.height,
                seed: Double(moon.index % 97) * 17 + Double(index + 1) * 7.3, tone: shape.tone, sharp: shape.sharp, mist: 1.1,
                snow: shape.sharp > 1 ? snow : snow * 0.5, dayOfYear: moon.dayOfYear)
        }
    }

    /// Low land between the walks, larger toward the edges.
    private static func low(of moon: InkLand.Moon) -> [InkPage.Hill] {
        let isWinter = moon.dayOfYear > 335 || moon.dayOfYear < 60
        let reach = moon.top - moon.foot - (moon.hasSky ? 760 : 60), count = max(0, Int(reach / 135))
        return (0..<count).map { index in
            let r = EmakiRandom(moon.index * 131 + index), isLeft = (index + moon.index).isMultiple(of: 2), isMiddle = index % 4 == 2
            let far = r() * 150, height = isMiddle ? 55 + 25 * r() : 90 + 70 * r()
            return InkPage.Hill(
                x: isMiddle ? 380 + 240 * r() : (isLeft ? 20 + far : 980 - far), base: moon.foot + 70 + Double(index) * 135 + r() * 40,
                width: 370 + 60 * r(), height: height, seed: Double(moon.index % 97) * 17 + 90 + Double(index) * 7.3,
                tone: isMiddle ? 0.34 : 0.42 + 0.14 * r(), sharp: 0.45, mist: 1.05, snow: isWinter ? 0.35 : 0, dayOfYear: moon.dayOfYear)
        }.reversed()
    }
}
