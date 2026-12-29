import Foundation

/// The hills of one moon, from back to front. They depend only on the moon, on how high it has grown and on the words
/// between them, and are counted from its foot, so a new walk adds hills above and leaves the ones farther down.
enum InkHills {
    static func of(_ moon: InkLand.Moon, words: [InkLand.Words] = []) -> [InkPage.Hill] {
        (moon.hasSky ? range(of: moon) : []) + low(of: moon).compactMap { clear($0, of: words) }.sorted { $0.base > $1.base }
    }

    /// Moves a hill by as little as it takes to leave the words on bare paper. Between large words only a low one
    /// has room, or none.
    private static func clear(_ hill: InkPage.Hill, of words: [InkLand.Words]) -> InkPage.Hill? {
        for size in [1, 0.75, 0.5, 0.3] {
            var lower = hill
            lower.height *= size
            if let free = moved(lower, clearOf: words) { return free }
        }
        return nil
    }

    private static func moved(_ hill: InkPage.Hill, clearOf words: [InkLand.Words]) -> InkPage.Hill? {
        let farthest = 200.0
        let near = words.filter { $0.top > hill.base - farthest && $0.bottom < hill.base + hill.height * 1.1 + farthest }
            .compactMap { words in hill.crest(over: words.left...words.right).map { (crest: $0, words: words.bottom...words.top) } }
        func isFree(_ step: Double) -> Bool {
            !near.contains { ($0.crest.lowerBound + step...$0.crest.upperBound + step).overlaps($0.words) }
        }
        var moved = hill
        for step in stride(from: 0.0, through: farthest, by: 8) {
            guard let free = [-step, step].first(where: isFree) else { continue }
            moved.base += free
            return moved
        }
        return nil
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

extension InkPage.Hill {
    /// How high the dark part of the ridge reaches over this stretch of the page. Nil where the hill has run out.
    func crest(over span: ClosedRange<Double>) -> ClosedRange<Double>? {
        let nearest = min(max(x, span.lowerBound), span.upperBound), away = abs(nearest - x) / width
        guard away < 1 else { return nil }
        let most = height * pow(1 - pow(away, 1.25), EmakiMath.mix(1.05, 1.9, sharp * 0.5)) * 1.1
        return most < 12 ? nil : base + most * 0.25...base + most
    }
}
