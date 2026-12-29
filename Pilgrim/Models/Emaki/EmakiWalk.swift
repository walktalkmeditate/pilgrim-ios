import Foundation

/// One walk as the Emaki needs it. Its place on the map stays here: a painting gets only what
/// `EmakiBook` puts into an `EmakiMonth`.
struct EmakiWalk: Equatable, Sendable {
    var id: UUID
    var start, end: Date
    var km = 0.0, climb = 0.0, sitMinutes = 0.0, talkMinutes = 0.0
    /// Archived: only its date, distance, duration, talking and sitting are left.
    var isReleased = false
    /// Where it began.
    var latitude, longitude: Double?
    var condition: WeatherCondition?
    var temperature, humidity, windSpeed: Double?
    var mark: EmakiMark?
    var seekArrivals = 0, waypoints = 0
    var isHonor = false, honorArrival = false
    /// The walker's own words from before setting out. No painting ever gets them.
    var intention: String?
    /// Photo library identifiers, in the order they were taken.
    var photos: [String] = []
    /// Nil when the walk was too short to draw.
    var line: EmakiLine?

    var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// What the walker has chosen in settings.
struct EmakiWishes: Equatable, Sendable {
    /// Nil while Celestial awareness is off.
    var zodiac: ZodiacSystem?
    /// For walks without a location.
    var hemisphere = Hemisphere.northern
}
