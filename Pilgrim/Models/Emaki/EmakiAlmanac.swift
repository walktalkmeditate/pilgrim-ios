import CoreLocation
import Foundation

/// The sky over a walk. Days and nights follow the sun where the walk was, not the phone's time zone,
/// so traveling never repaints a finished moon.
enum EmakiAlmanac {
    static let night = -6.0

    static func calendar(at longitude: Double?) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: Int(((longitude ?? 0) / 15).rounded()) * 3600) ?? .gmt
        return calendar
    }

    /// Hours since local midnight by the sun, 0 to 24.
    static func hour(of date: Date, at longitude: Double) -> Double {
        let hours = date.timeIntervalSince1970 / 3600 + longitude / 15, left = hours.truncatingRemainder(dividingBy: 24)
        return left < 0 ? left + 24 : left
    }

    /// The walks with a place for each, for reading the sky only. Give them in order of time. A walk without a location
    /// borrows the nearest one in time, from its own moon or earlier, else the first one after it.
    static func placed(_ walks: [EmakiWalk]) -> [EmakiWalk] {
        let known = walks.filter { $0.latitude != nil && $0.longitude != nil }
        return walks.map { walk in
            if walk.latitude != nil, walk.longitude != nil { return walk }
            let end = LunationCalendar.lunation(containing: walk.start).end
            let nearest = known.prefix { $0.start < end }.min {
                abs($0.start.timeIntervalSince(walk.start)) < abs($1.start.timeIntervalSince(walk.start))
            } ?? known.first
            var placed = walk
            (placed.latitude, placed.longitude) = (nearest?.latitude, nearest?.longitude)
            return placed
        }
    }

    /// About how high the sun is where nobody knows the place.
    static func sunByClock(at date: Date) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
        return 45 * sin((hour - 6) / 12 * .pi)
    }

    /// Height of the sun halfway through each walk.
    static func sunHeights(_ walks: [EmakiWalk]) -> [Double] {
        placed(walks).map { walk in
            guard let latitude = walk.latitude, let longitude = walk.longitude else {
                return sunByClock(at: walk.middle)
            }
            return SolarHorizon.solarAltitude(date: walk.middle, latitude: latitude, longitude: longitude)
        }
    }

    /// Day of the year at full moon. In the south it is moved by half a year, to give the season there.
    static func dayOfYear(_ lunation: Lunation, isSouthern: Bool) -> Double {
        let day = Double(calendar(at: nil).ordinality(of: .day, in: .year, for: lunation.fullMoon) ?? 1)
        return isSouthern ? (day + 182).truncatingRemainder(dividingBy: 365) + 1 : day
    }

    /// The app's own colors for the solstices and equinoxes, as in the asset catalog in light mode.
    static func turningColor(_ marker: SeasonalMarker) -> [Double]? {
        switch marker {
        case .springEquinox: [116, 180, 149]
        case .summerSolstice: [201, 166, 70]
        case .autumnEquinox: [139, 68, 85]
        case .winterSolstice: [35, 119, 164]
        default: nil
        }
    }

    static func isEclipsed(_ walk: EmakiWalk) -> Bool {
        AstronomicalEvents.eclipse(on: walk.start, calendar: calendar(at: walk.longitude)).map { $0.type != .penumbral } ?? false
    }

    static func hasMeteors(_ walk: EmakiWalk, sun: Double) -> Bool {
        sun < night && AstronomicalEvents.meteorShower(on: walk.start, calendar: calendar(at: walk.longitude)) != nil
    }

    static func isSupermoon(_ lunation: Lunation) -> Bool {
        AstronomicalEvents.supermoon(near: lunation.fullMoon, calendar: calendar(at: nil)) != nil
    }

    /// The second full moon in one calendar month.
    static func isBlueMoon(_ lunation: Lunation, longitude: Double?) -> Bool {
        let before = LunationCalendar.lunation(at: lunation.index - 1).fullMoon
        return calendar(at: longitude).isDate(before, equalTo: lunation.fullMoon, toGranularity: .month)
    }

    /// The sign the full moon stands in.
    static func sign(_ lunation: Lunation, _ system: ZodiacSystem) -> EmakiSign? {
        let moon = CelestialCalculator.snapshot(for: lunation.fullMoon, system: system).positions.first { $0.planet == .moon }
        let sign = system == .tropical ? moon?.tropical.sign : moon?.sidereal.sign
        return sign.flatMap { EmakiSign.allCases.indices.contains($0.rawValue) ? EmakiSign.allCases[$0.rawValue] : nil }
    }

    /// The element most often strongest over these walks.
    static func element(_ walks: [EmakiWalk], _ system: ZodiacSystem) -> EmakiElement? {
        var totals: [ZodiacSign.Element: Int] = [:]
        for walk in walks {
            totals.merge(CelestialCalculator.snapshot(for: walk.start, system: system).elementBalance.counts, uniquingKeysWith: +)
        }
        let order = ZodiacSign.Element.allCases
        guard let most = totals.values.max(), let strongest = order.first(where: { totals[$0] == most }) else { return nil }
        return EmakiElement(rawValue: strongest.rawValue)
    }
}
