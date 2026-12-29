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

    /// Farther from a pass than this the trail does not feel it.
    static let passReach = 600.0
}
