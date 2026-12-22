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
        var index: Int
        var km, climb, sitMinutes, talkMinutes: Double
        /// Two colors for each photo, as 0...255 RGB.
        var photos: [[[Double]]]
        var condition: EmakiWeather
        var windSpeed, sunElevation: Double
        /// 161 values around 1: how long the walker lingered at each step along the route.
        var dwell: [Double]
        /// Shape only, already turned to its long axis.
        var route: [[Double]]
        /// 65 heights from 0 to 1, or nil without altitude.
        var profile: [Double]?
        var mark: EmakiMark?
        var seekArrivals: Int
        var honorArrival: Bool
        var waypoints: Int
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
    var meteors, supermoon, winterSolstice: Bool
    var turningPigment: [Double]?
    var element: EmakiElement?
    var sign: EmakiSign?
    /// Overrides the tree the season would choose. Only fixtures set it.
    var tree: EmakiTree?
    var walks: [Walk]
    var released: [Released]
}

struct EmakiComposition: Codable, Equatable {
    var scene: EmakiSceneKind
    var month: EmakiMonth
}
