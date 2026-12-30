import Foundation

/// What is in the air over a season. Every place comes from the time and a number alone, so nothing is kept and nothing grows,
/// however long somebody looks.
enum InkAir: CaseIterable {
    case snow, petals, dragonflies, fireflies, leaves, rain

    /// `day` is the northern day of the year. Between the seasons the air is clear.
    init?(day: Double, isDark: Bool) {
        switch day {
        case ..<60, 335...: self = .snow
        case 75..<140: self = .petals
        case 150..<250: self = isDark ? .fireflies : .dragonflies
        case 265..<335: self = .leaves
        default: return nil
        }
    }

    var count: Int {
        switch self {
        case .snow: 26
        case .petals: 9
        case .leaves: 7
        case .fireflies: 9
        case .dragonflies: 2
        case .rain: 34
        }
    }

    struct Mote: Equatable { var x, y, size, turn, alpha: Double }

    /// How far above and below the screen they come and go.
    static let margin = 40.0

    /// One of them at `time` seconds, on a page 1000 wide. `top` is how far the land has been moved up and `height` the height of
    /// the screen. It has a place on the land, so that a finger moves it together with everything else, and only comes back at
    /// the other end once it is out of sight.
    func mote(_ index: Int, at time: Double, top: Double, height: Double) -> Mote {
        let own = EmakiRandom(index &* 977 &+ 31), first = own(), second = own(), third = own(), span = height + 2 * Self.margin
        let fall: Double, sway: Double, drift: Double
        switch self {
        case .snow: (fall, sway, drift) = (16 + 20 * second, 26 * sin(time * 0.32 + Double(index)), time * 5 * second)
        case .petals: (fall, sway, drift) = (20 + 12 * second, 44 * sin(time * 0.5 + first * 6), time * 9)
        case .leaves: (fall, sway, drift) = (24 + 14 * second, 60 * sin(time * 0.6 + first * 6), time * 4)
        // Slanting, as it is painted.
        case .rain: (fall, sway, drift) = (760 + 260 * second, 0, -time * (152 + 52 * second))
        case .fireflies: (fall, sway, drift) = (5 * sin(time * 0.21 + second * 6), 46 * sin(time * 0.27 + first * 6), 0)
        case .dragonflies: (fall, sway, drift) = (0, 90 * sin(time * 0.4 + first * 6) + 8 * sin(time * 2.3 + second * 6), 0)
        }
        // Fireflies and dragonflies stay near a place. The others fall through all of them.
        let isFalling = self != .fireflies && self != .dragonflies
        let land = first * span * 7 + (isFalling ? fall * time : 6 * fall + 26 * cos(time * 0.7 + third * 6))
        let y = Self.wrapped(land - top, span) - Self.margin
        let edge = EmakiMath.smoothstep(-Self.margin, 90, y) * (1 - EmakiMath.smoothstep(height - 60, height + Self.margin, y))
        let light: Double = switch self {
        case .snow: 0.45 + 0.4 * second
        case .petals, .leaves: 0.8
        case .rain: 0.3 + 0.3 * second
        case .dragonflies: 0.75
        // They light up one after the other, and most of the time they do not.
        case .fireflies: pow(max(0, sin(time * (0.5 + 0.25 * second) + third * 6.28)), 3)
        }
        let turn: Double = switch self {
        case .snow, .fireflies: 0
        case .rain: 0.197
        case .petals, .leaves: 1.1 * sin(time * 0.9 + first * 9) + third * 3
        case .dragonflies: 0.22 * sin(time * 0.9 + first * 9)
        }
        return Mote(x: Self.wrapped(third * 1000 + sway + drift, 1000), y: y + top, size: 0.7 + 0.6 * second, turn: turn, alpha: edge * light)
    }

    private static func wrapped(_ value: Double, _ span: Double) -> Double {
        let left = value.truncatingRemainder(dividingBy: span)
        return left < 0 ? left + span : left
    }
}

/// A short stroke of light on water, there for a moment and then somewhere else.
struct InkGlint: Equatable {
    static let count = 4
    var x, y, length, alpha: Double

    /// `spots` lie on the water, on a page 1000 wide. A lake shows them over its whole width, a stream only where it runs.
    static func at(_ time: Double, number: Int, of spots: [(x: Double, y: Double)], width: Double, seed: Int) -> InkGlint {
        guard !spots.isEmpty else { return InkGlint(x: 0, y: 0, length: 0, alpha: 0) }
        let clock = time * 0.16 + Double(number) * 0.37 + Double(seed % 97) * 0.13, turn = clock.rounded(.down), within = clock - turn
        let own = EmakiRandom(Int(turn) &* 31 &+ number &* 7 &+ seed), spot = spots[min(spots.count - 1, Int(own() * Double(spots.count)))]
        let light = sin(within * .pi)
        return InkGlint(x: spot.x + within * 10 - 5, y: spot.y, length: width * (0.08 + 0.1 * own()), alpha: light * light)
    }

    /// Places on a lake or a stream that lies like this.
    static func spots(on walk: EmakiMonth.Walk, x: Double, y: Double, width: Double, tilt: Double) -> [(x: Double, y: Double)] {
        guard !walk.route.isEmpty else { return [] }
        let line = walk.isLoop
            ? EmakiStage.shore(of: walk.route, x: x, y: y, width: width, tilt: tilt)
            : EmakiStage.middleLine(of: walk.route, x: x, y: y, width: width * 0.88, tilt: tilt)
        return stride(from: 0, to: line.count, by: max(1, line.count / 24)).enumerated().map { number, index in
            // Well inside the shore, at every distance from the middle.
            let inward = walk.isLoop ? 0.15 + 0.55 * Double(number * 5 % 8) / 8 : 1
            return (x + (Double(line[index].x) - x) * inward, y + (Double(line[index].y) - y) * inward)
        }
    }
}

/// When there is movement at all. The painting is complete without it.
struct InkCalm: Equatable {
    /// Somebody may have put the phone down with the land on it.
    static let patience = 60.0

    /// What can lie over the land. Each has its own owner, so none of them can lift another.
    enum Cover { case openedWalk, tabSheet, journalSheet, pathWalk, years }

    /// `isOnPath` because an opened walk covers only the side it was opened on.
    var isOnScreen = false, isOnPath = false, covers: Set<Cover> = [], isInFront = true, isWalking = false
    /// Reduce Motion, and Low Power Mode.
    var isStill = false, isSaving = false
    var lastTouch = 0.0

    /// Somebody looks at the land, and nothing lies over it.
    var isSeen: Bool { isOnScreen && covers.subtracting([isOnPath ? .openedWalk : .pathWalk]).isEmpty && isInFront && !isWalking }

    var isWanted: Bool { isSeen && !isStill && !isSaving }

    func isAwake(at time: Double) -> Bool { isWanted && time - lastTouch < Self.patience }

    mutating func cover(_ cover: Cover, _ isThere: Bool) { if isThere { covers.insert(cover) } else { covers.remove(cover) } }
}

/// How the walker stands, sits down and gets up.
struct InkRest: Equatable {
    static let patience = 4.0
    /// From standing to sitting.
    private(set) var depth = 0.0
    private var waited = 0.0
    /// Before they sit down for the first time in a visit, they look back once. It says that they can be spoken to.
    private var hasLookedBack = false
    private(set) var isLookingBack = false

    /// Somebody opens the Journal.
    mutating func visit() { hasLookedBack = false }

    /// On Path they are about to set out, and do not sit.
    mutating func pass(_ seconds: Double, isMoving: Bool, isOnPath: Bool) {
        let isSettled = !isMoving && !isOnPath
        waited = isSettled ? waited + seconds : 0
        if waited >= 1.6, !hasLookedBack { (hasLookedBack, isLookingBack) = (true, true) }
        if waited == 0 || waited > 3 { isLookingBack = false }
        depth = EmakiMath.clamp(depth + seconds * (waited > Self.patience ? 1.6 : -5))
    }

    /// 0 while they stand, and then the pictures of sitting down.
    var picture: Int { depth == 0 ? 0 : min(InkWalker.seats, 1 + Int(depth * Double(InkWalker.seats))) }
}
