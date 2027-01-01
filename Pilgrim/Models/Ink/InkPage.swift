import Foundation

/// The light the land is seen in, chosen by the theme.
enum InkPaper: String, Codable, CaseIterable { case light, dark, constellation }

/// Everything one page of the Journal is painted from, and nothing else, so that a page is painted again only when
/// something on it changed. A page is a window onto one long painting: what crosses its edge is on both pages.
///
/// Heights count upward from the first walk. New land is added on top, and what is already there stays where it is.
struct InkPage: Codable, Equatable {
    static let height = EmakiCanvas.h

    /// A clearing in the land, with its moon.
    struct Sky: Codable, Equatable {
        var moon: Int
        var top, dayOfYear, sunElevation: Double
        var isMoonLeft: Bool
        /// The sky goes dark and the moon copper.
        var isEclipsed = false
    }

    /// The house the trail begins at. Its last bend leads from below it to the door.
    struct Door: Codable, Equatable {
        var x, up, dayOfYear: Double
        /// The middle of its window, from the foot of the house.
        static let window = (x: 47.0, up: 39.0)
        /// Beside the house, where the trail turns to the door.
        var bend: Double { up + 10 }
    }

    /// The land of a moon that is painted by a rule of its own.
    struct Rare: Codable, Equatable {
        var rule: EmakiRule
        var foot, top: Double
    }

    /// A low sun at the edge of the page, beside a walk on a solstice or an equinox. Its light falls across the trail.
    struct Sun: Codable, Equatable {
        var turning: SeasonalMarker
        /// One of the two edges.
        var x, up: Double
        /// The height its light falls to on the other side.
        var reach: Double

        /// Farther than this, up or down, nothing of it is seen.
        static let light = 330.0
    }

    struct Hill: Codable, Equatable {
        var x, base, width, height, seed, tone, sharp, mist, snow, dayOfYear: Double
    }

    struct Water: Codable, Equatable {
        var x, up, width, dayOfYear: Double
        var walk: EmakiMonth.Walk
        /// How often this place had been walked by then. Water that is walked to again deepens, and later flowers.
        var visits = 1
        /// Whoever sat still beside it made it a mirror, and it holds the moon.
        var isMirror = false

        /// A loop keeps the proportions it was walked in, a little flattened, as land is from a hill.
        var tilt: Double {
            guard walk.isLoop else { return 0.8 }
            let ys = walk.route.map { $0[1] }, xs = walk.route.map { $0[0] }
            let across = (xs.max() ?? 0) - (xs.min() ?? 0), down = (ys.max() ?? 0) - (ys.min() ?? 0)
            return EmakiMath.clamp(across > 0 ? down / across * 0.8 : 0.5, 0.2, 0.75)
        }
    }

    /// What a walk left beside its water, standing on `base`.
    struct Mark: Codable, Equatable {
        var x, base, height: Double
        var trace: InkTrace
        var dayOfYear: Double
        /// From the walk, so that its tree always grows the same way.
        var seed: Int
    }

    /// What was said on a walk, in the air over it.
    struct Birds: Codable, Equatable {
        var x, up, minutes: Double
        var seed: Int
    }

    /// Where the trail goes over the mountain beside a moon.
    struct Pass: Codable, Equatable { var up, x: Double }

    /// Counted from the bottom.
    var number: Int
    var paper: InkPaper
    var skies: [Sky]
    /// From back to front.
    var hills: [Hill]
    var waters: [Water]
    var passes: [Pass]
    /// The part of the trail that shows here, with a little beyond both edges.
    var trailFrom, trailTo: Double
    /// Walks without water are a dot on the trail, and so is the place where water belongs to it.
    var dots: [Double]
    /// From the farthest to the nearest.
    var marks: [Mark] = []
    var birds: [Birds] = []
    var door: Door?
    var rares: [Rare] = []
    /// How many years ago the land above this page was walked, and the heights below which it is one more.
    var years = 0
    var turns: [Double] = []
    /// Nil and not empty, so that a page without one is kept under the name it always had.
    var suns: [Sun]?

    /// Whether everything that was on this page is still in its place. Something may have come, and it may look different.
    func holds(_ before: InkPage) -> Bool {
        before.passes == passes && before.door?.up == door?.up && Set(before.dots).isSubset(of: dots)
            && before.skies.allSatisfy { sky in skies.contains { $0.moon == sky.moon && $0.top == sky.top } }
            && before.waters.allSatisfy { water in waters.contains { $0.x == water.x && $0.up == water.up && $0.walk.route == water.walk.route } }
    }

    /// Years back, going over softly from one to the next.
    func age(at up: Double) -> Double {
        turns.reduce(Double(years)) { $0 + 1 - EmakiMath.smoothstep($1 - Self.turnReach, $1 + Self.turnReach, up) }
    }

    static let turnReach = 280.0

    var bottom: Double { Double(number) * Self.height }
    var top: Double { bottom + Self.height }

    func trail(at up: Double) -> Double { Self.trail(at: up, passes) }

    static func trail(at up: Double, _ passes: [Pass]) -> Double {
        var x = 500 + 78 * sin(up / 170 + 0.7) + 50 * sin(up / 97 + 2) + 20 * sin(up / 41)
        for pass in passes where abs(up - pass.up) < Self.passReach {
            x = EmakiMath.mix(x, pass.x + 34 * sin(up / 74), exp(-pow((up - pass.up) / 250, 4)))
        }
        return x
    }

    /// The light of a stone lantern stands a little over half its height.
    static func lantern(of mark: Mark) -> (x: Double, up: Double, radius: Double) {
        let height = mark.height * 0.56
        return (mark.x, mark.base + height * 0.64, height * 0.2)
    }

    /// Farther from a pass than this the trail does not feel it.
    static let passReach = 600.0
}
