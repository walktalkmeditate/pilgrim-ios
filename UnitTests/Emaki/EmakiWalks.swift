import Foundation
@testable import Pilgrim

/// Made-up walks for the Emaki tests. The places are in the open sea.
enum EmakiWalks {
    /// A date this many days into a moon.
    static func day(_ day: Double, of moon: Int) -> Date {
        LunationCalendar.lunation(at: moon).start.addingTimeInterval(day * 86_400)
    }

    /// Noon by the sun on that day, moved by `hours`.
    static func hour(_ hours: Double, day: Int, of moon: Int, longitude: Double = 0) -> Date {
        let start = Self.day(Double(day), of: moon).timeIntervalSince1970, midnight = (start / 86_400).rounded(.down) * 86_400
        return Date(timeIntervalSince1970: midnight + (hours - longitude / 15) * 3600)
    }

    static func walk(_ start: Date, latitude: Double? = 40, longitude: Double? = 0, _ change: (inout EmakiWalk) -> Void = { _ in }) -> EmakiWalk {
        var walk = EmakiWalk(id: UUID(), start: start, end: start.addingTimeInterval(3600), km: 3)
        walk.latitude = latitude
        walk.longitude = longitude
        change(&walk)
        return walk
    }

    /// Walks at noon on days 1, 2, 3… of a moon.
    static func moon(_ moon: Int, count: Int, _ change: (inout EmakiWalk, Int) -> Void = { _, _ in }) -> [EmakiWalk] {
        (0..<count).map { index in walk(hour(12, day: 1 + index, of: moon)) { change(&$0, index) } }
    }

    /// Fixes along a line given in meters east and north of a place, one every ten seconds.
    static func fixes(_ meters: [(east: Double, north: Double)], latitude: Double = 40, longitude: Double = 0) -> [EmakiFix] {
        meters.enumerated().map { index, place in
            EmakiFix(
                latitude: latitude + place.north / 111_320,
                longitude: longitude + place.east / 111_320 / cos(latitude * .pi / 180), altitude: 0,
                time: Date(timeIntervalSince1970: 1_800_000_000 + Double(index) * 10))
        }
    }

    static func circle(radius: Double = 300, east: Double = 0, from turn: Double = 0) -> [(east: Double, north: Double)] {
        (0...120).map { step in
            let angle = (Double(step) / 120 + turn) * 2 * .pi
            return (east + cos(angle) * radius, sin(angle) * radius)
        }
    }

    static func straight(_ length: Double = 1000, heading degrees: Double = 0, back: Bool = false) -> [(east: Double, north: Double)] {
        let out = (0...60).map { Double($0) / 60 * length }, all = back ? out + out.reversed() : out
        return all.map { ($0 * cos(degrees * .pi / 180), $0 * sin(degrees * .pi / 180)) }
    }

    static let loop = EmakiLine(fixes(circle()))
    static let line = EmakiLine(fixes(straight()))
}
