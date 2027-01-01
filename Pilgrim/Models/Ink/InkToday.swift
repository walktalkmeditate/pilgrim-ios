import Foundation

/// Path: this hour over the land of this moon so far. Plain values, and everything its painting is made of.
///
/// Heights count downward from the top of the screen, on a page 1000 wide. The land begins a little below the screen.
struct InkToday: Codable, Equatable, Sendable {
    /// What the screen leaves for the painting.
    struct Room: Codable, Equatable, Sendable {
        /// Where the walker stands, above the choices.
        var stand: Double
        /// The lower edge of the screen.
        var foot: Double
        /// How far down the clock reaches.
        var clock: Double
    }

    struct Moon: Codable, Equatable, Sendable {
        /// How much of it is lit, from 0 to 1.
        var lit: Double
        var isRightSide: Bool
        /// Where another moon is already in the picture.
        var isHidden = false
    }

    struct Mark: Codable, Equatable, Sendable {
        var trace: InkTrace
        var seed: Int
    }

    /// What the last walk was made in. It stays for a day.
    enum Weather: Codable, Equatable, Sendable { case rain, snow, mist }

    var paper: InkPaper
    var mode: WalkMode
    var room: Room
    var dayOfYear, sunElevation: Double
    var moon: Moon
    /// The largest water of this moon. A new moon has none, and nearly bare paper.
    var water: EmakiMonth.Walk?
    /// What its last walks left, at most two, the newest first.
    var marks: [Mark]
    /// How high the land is, and where its trail goes beside the last moons.
    var landHeight: Double
    var passes: [InkPage.Pass]
    var weather: Weather?

    // MARK: - Where things are

    /// On a short screen the land lies closer to the walker, or there would be no sky.
    var horizon: Double { room.stand - EmakiMath.mix(400, 474, EmakiMath.clamp((room.stand - 1000) / 600)) }
    /// How large mountains and moon are.
    var scale: Double { EmakiMath.clamp(horizon / 1130, 0.62, 1) }
    var moonRadius: Double { 92 * max(0.8, scale) }
    var moonMiddle: (x: Double, y: Double) { (742, max(room.clock + moonRadius + 30, horizon * 0.35)) }
    /// Where the newest walk's land begins.
    var landTop: Double { room.foot + room.clock }
    /// The painting goes over into the land from the lower edge of the screen down to here.
    var end: Double { landTop + 110 }
    var windowCount: Int { Int((end / EmakiCanvas.h).rounded(.up)) }

    /// Where its water lies, and where what the walks left stands: beside the trail, near and far.
    var waterPlace: (x: Double, y: Double, width: Double, tilt: Double) { (700, room.stand - 262, 340, water?.isLoop == true ? 0.24 : 0.36) }
    static let spots = [(x: 878.0, down: -55.0, height: 235.0), (x: 140, down: -165, height: 215)]

    /// Where the trail comes into sight, and whoever is on it now.
    var farthest: (x: Double, y: Double) { (trail(at: trailStart), trailStart - 5) }
    /// The lantern for a walk on this day in another year, afloat on the water, or beside the trail where there is none.
    var floating: (x: Double, y: Double) { (735, room.stand - 250) }
    /// Its words stand to the left of it, clear of what a walk left on the right.
    static let floatingWords = 650.0

    /// 1 at night, 0 by day.
    var night: Double { 1 - EmakiMath.smoothstep(-9, -3, sunElevation) }
    /// Where the sky is dark, words over it are light on every paper.
    var isDarkAbove: Bool { paper != .light || sunElevation < -3 }
    var isDarkBelow: Bool { paper != .light || night > 0.4 }

    // MARK: - The trail

    var trailStart: Double { horizon + (mode == .seek ? 197 : 138) }

    /// From far away toward the walker, and from there on the land's own trail.
    func trail(at y: Double) -> Double {
        let near = pow(EmakiMath.clamp((y - horizon - 138) / 992), 1 / 1.75), far = pow(near, 1.75)
        let path = EmakiMath.mix(470, 520, far) + sin(near * 6.6 + 0.4) * EmakiMath.mix(26, 150, near), bend = becomesLand(y)
        return bend == 0 ? path : EmakiMath.mix(path, InkPage.trail(at: up(at: y), passes), bend)
    }

    func trailHalfWidth(at y: Double) -> Double {
        let noise = EmakiNoise.shared
        let path = EmakiMath.mix(2.5, 21, EmakiMath.smoothstep(horizon + 138, room.stand + 36, y)) * (0.85 + 0.3 * noise(y * 0.012, 4))
        return EmakiMath.mix(path, 8.5 * (0.7 + 0.7 * noise(up(at: y) * 0.012, 4)), becomesLand(y))
    }

    /// The same place counted as the land counts.
    func up(at y: Double) -> Double { landHeight + landTop - y }

    private func becomesLand(_ y: Double) -> Double {
        EmakiMath.smoothstep(room.stand + 56, min(room.stand + 556, room.foot - 30), y)
    }
}
