import Foundation

enum EmakiSceneKind: String, Codable, CaseIterable {
    case range, lakes, river, lanterns, tree, still, reeds, rain, snow, meadow, gates, flock
}

enum EmakiVisitor: String, Codable, CaseIterable {
    case owl, hare, crane, goose, goat, crow, frog, fox, kite, dragonfly, deer, turtle
}

enum EmakiRule: String, Codable { case eclipse, blueMoon, noWalks }
enum EmakiMark: String, Codable { case transformative, peaceful, extraordinary }
enum EmakiElement: String, Codable { case fire, earth, air, water }
enum EmakiWeather: String, Codable { case clear, overcast, rain, snow, wind }

enum EmakiSign: String, Codable, CaseIterable {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces
}

enum EmakiTree: String, Codable { case bare, broad, pine, willow, ginkgo }

/// Everything one painting is made from. Plain values: no database objects,
/// no dates, no coordinates that could be placed on a map.
struct EmakiMonth: Codable, Equatable {
    struct Walk: Codable, Equatable {
        /// Position in `walks`.
        var index: Int
        var km, climb, sitMinutes, talkMinutes: Double
        /// Two colors for each photo, as 0...255 RGB.
        var photos: [[[Double]]]
        var condition: EmakiWeather
        var windSpeed, sunElevation: Double
        /// 161 values around 1: how long the walker lingered at each step along the route.
        var dwell: [Double]
        /// Shape only, already turned to its long axis. Empty when it was too short to draw.
        var route: [[Double]]
        /// 65 heights from 0 to 1, or nil without altitude.
        var profile: [Double]?
        var mark: EmakiMark?
        var seekArrivals: Int
        var honorArrival: Bool
        var waypoints: Int
        /// Walks with the same number were in the same place and share one lake. Nil shares with nobody.
        var place: Int?
        /// Position among the walks the moon was finished with. Nil is the same as `index`.
        var seat: Int?
    }

    struct Released: Codable, Equatable {
        var km, sunElevation: Double
    }

    /// Lunation index. Seeds every stream of chance in the painting.
    var id: Int
    var dayOfYear, sunElevation, temperature, humidity: Double
    /// Visits so far to the place walked most, and the walk whose water it is.
    var visits: Int
    var returningWalk: Int?
    var rule: EmakiRule?
    var visitor: EmakiVisitor?
    /// The walk it came for.
    var visitorWalk: Int?
    var meteors, supermoon, winterSolstice: Bool
    var turningPigment: [Double]?
    var element: EmakiElement?
    var sign: EmakiSign?
    /// The great tree. Nil leaves it to the brush, which may choose another when the month's walks change.
    var tree: EmakiTree?
    var walks: [Walk]
    var released: [Released]
    /// How many walks and places the moon was finished with, so that one archived since leaves its seat empty and the
    /// others where they are. Nil counts the walks that are here.
    var seats, places: Int?
}

struct EmakiComposition: Codable, Equatable {
    var scene: EmakiSceneKind
    var month: EmakiMonth
}

extension EmakiMonth.Walk {
    static let longestRoute = 181

    /// Comes back to where it began and goes around something. Out and back along one road does not.
    var isLoop: Bool { Self.isLoop(route) }

    static func isLoop(_ route: [[Double]]) -> Bool {
        guard let first = route.first, let last = route.last else { return false }
        let xs = route.map { $0[0] }, ys = route.map { $0[1] }
        let across = (xs.max() ?? 0) - (xs.min() ?? 0), down = (ys.max() ?? 0) - (ys.min() ?? 0), page = across * down
        guard page > 0 else { return false }
        let gap = hypot(last[0] - first[0], last[1] - first[1]) / max(across, down)
        let twiceInside = zip(route, route.dropFirst() + [first]).reduce(0.0) { $0 + $1.0[0] * $1.1[1] - $1.1[0] * $1.0[1] }
        return gap < 0.35 && abs(twiceInside) / 2 / page > 0.12
    }

    fileprivate var isPaintable: Bool {
        let numbers = [km, climb, sitMinutes, talkMinutes, windSpeed, sunElevation] + dwell + (profile ?? []) + route.joined()
        return numbers.allSatisfy(\.isFinite) && talkMinutes >= 0 && (0..<Int(Int16.max)).contains(index)
            && route.allSatisfy { $0.count == 2 } && photos.joined().allSatisfy { $0.count == 3 && $0.allSatisfy(\.isFinite) }
    }

    /// Lakes take longer with every point, and more than this no longer shows.
    fileprivate var shortened: EmakiMonth.Walk {
        guard route.count > Self.longestRoute else { return self }
        var walk = self
        let steps = Self.longestRoute - 1
        walk.route = (0...steps).map { route[$0 * (route.count - 1) / steps] }
        return walk
    }
}

extension EmakiMonth {
    var seatCount: Int { max(seats ?? 0, walks.count) }

    /// Whether some place has been walked often enough for its water to grow.
    var hasReturningLake: Bool { visits >= 3 && returningWalk != nil }

    /// This month made ready for the painter, or nil when a value in it cannot be painted.
    func prepared() -> EmakiMonth? {
        let numbers = [dayOfYear, sunElevation, temperature, humidity] + (turningPigment ?? [])
            + released.flatMap { [$0.km, $0.sunElevation] }
        guard numbers.allSatisfy(\.isFinite), turningPigment?.count ?? 3 == 3, abs(id) < 1_000_000_000,
              released.count < Int(Int16.max), walks.allSatisfy(\.isPaintable) else { return nil }
        var month = self
        month.walks = walks.map(\.shortened)
        return month
    }
}
