import CoreGraphics
import Foundation

/// A place to sit: one of the walker's own waters, as wide as the screen, at the hour it is. Plain values, and everything its
/// painting is made of.
///
/// Heights count downward from the top of the screen, on a page 1000 wide.
struct InkSitting: Equatable, Sendable {
    let paper: InkPaper
    /// The height of the screen.
    let tall: Double
    let dayOfYear, sunElevation: Double
    let water: EmakiMonth.Walk
    /// Where the water ends, and where the breath lies on it.
    let shore: [CGPoint]
    let moon: (x: Double, y: Double, radius: Double)

    /// Without a route it is a small still pond.
    init(paper: InkPaper, tall: Double, dayOfYear: Double, sunElevation: Double, route: [[Double]]?) {
        (self.paper, self.tall, self.dayOfYear, self.sunElevation) = (paper, tall, dayOfYear, sunElevation)
        water = Self.still(route, sunElevation: sunElevation)
        let route = water.route
        let room = EmakiMath.clamp((tall - 1779) / 395), horizon = Self.horizon(tall)
        place = (500, horizon + EmakiMath.mix(430, 487, room), 900, EmakiMath.mix(0.5, 0.56, room))
        shore = EmakiStage.shore(of: route, x: place.x, y: place.y, width: place.width, tilt: place.tilt)
        let widest = Self.widest(of: shore)
        moon = (widest.x, widest.y, EmakiMath.clamp(widest.away * 0.62, 66, 122))
        seat = Self.seat(tall)
    }

    let place: (x: Double, y: Double, width: Double, tilt: Double)
    /// Where the walker sits.
    let seat: (x: Double, y: Double)

    static func == (a: Self, b: Self) -> Bool {
        (a.paper, a.tall, a.dayOfYear, a.sunElevation) == (b.paper, b.tall, b.dayOfYear, b.sunElevation) && a.water == b.water
    }

    var horizon: Double { Self.horizon(tall) }
    private static func seat(_ tall: Double) -> (x: Double, y: Double) { (300, horizon(tall) + EmakiMath.mix(830, 922, EmakiMath.clamp((tall - 1779) / 395))) }
    private static func horizon(_ tall: Double) -> Double { min(600, tall * 0.275) }
    /// Below this the time and the rest may stand.
    var words: Double { Self.words(tall) }
    static func words(_ tall: Double) -> Double { seat(tall).y + 36 }
    var windowCount: Int { Int((tall / EmakiCanvas.h).rounded(.up)) }

    /// The same land as on Path, by the same light, and no moon in the sky: there is one on the water already.
    var land: InkToday {
        InkToday(
            paper: paper, mode: .wander, room: .init(stand: horizon + 400, foot: tall, clock: 0), dayOfYear: dayOfYear, sunElevation: sunElevation,
            moon: .init(lit: 0, isRightSide: true, isHidden: true), water: nil, marks: [], landHeight: 0, passes: [])
    }

    /// High noon and deep night each look the same for hours.
    func isAnotherLight(than other: InkSitting) -> Bool {
        abs(EmakiMath.clamp(sunElevation, -24, 14) - EmakiMath.clamp(other.sunElevation, -24, 14)) >= 3
    }

    // MARK: - Which water

    /// The round walk that began closest, and of those from the same place the latest. Nil before the first.
    static func water(of walks: [EmakiWalk], near here: (latitude: Double, longitude: Double)?) -> EmakiWalk? {
        let round = walks.filter { walk in !walk.isReleased && walk.line.map { EmakiMonth.Walk.isLoop($0.route) } ?? false }
        guard let here else { return round.last }
        return round.enumerated().min { a, b in (degrees(to: a.element, from: here), -a.offset) < (degrees(to: b.element, from: here), -b.offset) }?.element
    }

    /// Rough, and to about a hundred meters, so that the same doorstep is the same place every time.
    private static func degrees(to walk: EmakiWalk, from here: (latitude: Double, longitude: Double)) -> Double {
        guard let latitude = walk.latitude, let longitude = walk.longitude else { return .infinity }
        let east = abs((longitude - here.longitude + 540).truncatingRemainder(dividingBy: 360) - 180) * cos(here.latitude * .pi / 180)
        return (hypot(latitude - here.latitude, east) * 1000).rounded()
    }

    /// Water and nothing else about a walk. Without a route it is a small still pond.
    static func still(_ route: [[Double]]? = nil, sunElevation: Double = 0) -> EmakiMonth.Walk {
        EmakiMonth.Walk(
            index: 0, km: 0, climb: 0, sitMinutes: 0, talkMinutes: 0, photos: [], condition: .clear, windSpeed: 0, sunElevation: sunElevation,
            dwell: [], route: route ?? pond, profile: nil, mark: nil, seekArrivals: 0, honorArrival: false, waypoints: 0)
    }

    private static let pond: [[Double]] = (0..<90).map { step in
        let turn = Double(step) / 90 * 2 * .pi, wide = 1 + 0.07 * sin(turn * 2 + 0.7) + 0.05 * sin(turn * 3 + 2)
        return [0.5 + 0.3 * cos(turn) * wide, 0.5 + 0.4 * sin(turn) * wide]
    }

    /// The middle of a bent lake may be land, so the moon looks for the place farthest from every shore.
    static func widest(of shore: [CGPoint]) -> (x: Double, y: Double, away: Double) {
        let path = CGMutablePath()
        path.addLines(between: shore)
        path.closeSubpath()
        let box = path.boundingBox
        var best = (x: Double(box.midX), y: Double(box.midY), away: 0.0)
        for row in 1..<20 {
            for column in 1..<32 {
                let point = CGPoint(x: box.minX + box.width * CGFloat(column) / 32, y: box.minY + box.height * CGFloat(row) / 20)
                guard path.contains(point) else { continue }
                // The water is seen from the side, so down is farther than it looks.
                let away = shore.map { hypot($0.x - point.x, ($0.y - point.y) * 1.5) }.min() ?? 0
                if away > best.away { best = (point.x, point.y, away) }
            }
        }
        return best
    }
}

/// One part of a breath, as the screen has just begun it.
struct InkBreath: Equatable {
    var phase: BreathPhase?
    var began, lasts: Double

    /// For sitting without a rhythm.
    static let still = InkBreath(phase: nil, began: 0, lasts: 0)
    static let ringLasts = 6.5

    /// How open the moon is, from 0 to 1.
    func open(at time: Double) -> Double {
        let part = lasts > 0 ? EmakiMath.clamp((time - began) / lasts) : 1, eased = 0.5 - 0.5 * cos(part * .pi)
        return switch phase {
        case .inhale: eased
        case .holdIn: 1
        case .exhale: 1 - eased
        case .holdOut: 0
        case nil: 0.6
        }
    }

    /// The ring that leaves with the breath out: how far it has come and how much of it can be seen, both from 0 to 1.
    func ring(at time: Double) -> (reach: Double, alpha: Double)? {
        guard phase == .exhale else { return nil }
        let part = (time - began) / Self.ringLasts
        return (0..<1).contains(part) ? (1 - (1 - part) * (1 - part), 1 - part) : nil
    }
}

/// At first a breeze breaks the moon on the water into pieces. Only time calms it, the same for everyone.
enum InkSettling {
    static let strips = 18, lasts = 600.0

    static func unrest(after seconds: Double) -> Double { 1 - EmakiMath.smoothstep(0, lasts, seconds) }

    /// How far to the side this strip of the moon lies, in widths of the moon.
    static func shift(_ strip: Int, at time: Double, unrest: Double) -> Double {
        guard unrest > 0 else { return 0 }
        let own = Double(strip) * 2.4, wave = sin(time * 0.9 + own) + 0.55 * sin(time * 1.7 - own * 1.6)
        return wave * 0.16 * unrest * (0.35 + 0.65 * Double(strip) / Double(strips - 1))
    }
}

/// Every five minutes one thing comes down onto the water.
struct InkFall: Equatable {
    static let every = 300.0, falls = 6.0, lasts = 50.0
    /// Beside and above the place where it lands, on a page 1000 wide.
    var aside, up, turn, alpha: Double

    static func kind(on day: Double) -> InkAir {
        switch day {
        case 60..<150: .petals
        case 150..<250: .fireflies
        case 250..<335: .leaves
        default: .snow
        }
    }

    static func at(_ age: Double, number: Int) -> InkFall {
        let q = EmakiMath.clamp(age / falls), own = Double(number) * 1.3, left = 1 - q
        return InkFall(
            aside: 110 * left * sin(age * 1.3 + own) + max(0, age - falls) * 0.5, up: -560 * left, turn: q < 1 ? 1.1 * sin(age * 1.6 + own) : 0.3 * sin(own),
            alpha: EmakiMath.smoothstep(0, 1, age) * (1 - EmakiMath.smoothstep(lasts - 8, lasts, age)))
    }
}
