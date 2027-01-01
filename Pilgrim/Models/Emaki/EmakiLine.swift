import Foundation

/// One recorded place along a walk.
struct EmakiFix: Equatable, Sendable {
    var latitude, longitude, altitude: Double
    var time: Date

    var isReal: Bool { abs(latitude) <= 90 && abs(longitude) <= 180 && altitude.isFinite }
}

/// A route turned into a shape that no longer says where it was, and a trail that does.
struct EmakiLine: Equatable, Sendable {
    static let steps = 160

    /// 161 evenly spaced points, turned to the long axis, with the longer side one unit long.
    var route: [[Double]]
    /// How long the walker lingered at each point, around 1.
    var dwell: [Double]
    /// 65 heights from 0 to 1, or nil when the walk was flat or had no altitude.
    var profile: [Double]?
    /// Never leaves the device and never reaches a painting. Only tells whether two walks share a path.
    var trail: EmakiTrail

    /// Nil under 20 points or 100 meters.
    init?(_ recorded: [EmakiFix]) {
        let fixes = recorded.filter(\.isReal)
        guard fixes.count >= 20, let first = fixes.first else { return nil }
        let meters = EmakiTrail.metersPerDegree, narrowing = max(0.01, cos(first.latitude * .pi / 180))
        let places = fixes.map { fix in
            // A walk across the date line continues instead of circling the earth.
            let east = (fix.longitude - first.longitude + 540).truncatingRemainder(dividingBy: 360) - 180
            return SIMD2(east * narrowing * meters, (first.latitude - fix.latitude) * meters)
        }
        var walked = [0.0]
        for (a, b) in zip(places, places.dropFirst()) { walked.append(walked[walked.count - 1] + Self.length(b - a)) }
        let total = walked[walked.count - 1]
        guard total >= 100 else { return nil }

        var points: [SIMD2<Double>] = [], heights: [Double] = [], times: [Double] = [], index = 0
        for step in 0...Self.steps {
            let distance = total * Double(step) / Double(Self.steps)
            while index < places.count - 2, walked[index + 1] < distance { index += 1 }
            let gap = walked[index + 1] - walked[index]
            let share = gap > 0 ? EmakiMath.clamp((distance - walked[index]) / gap) : 0
            points.append(places[index] + (places[index + 1] - places[index]) * share)
            // Between fixes, because a short walk has fewer fixes than steps.
            let a = fixes[index], b = fixes[index + 1]
            heights.append(EmakiMath.mix(a.altitude, b.altitude, share))
            times.append(EmakiMath.mix(a.time.timeIntervalSinceReferenceDate, b.time.timeIntervalSinceReferenceDate, share))
        }
        route = Self.turned(points)
        dwell = Self.lingering(times)
        profile = Self.outline(heights)
        trail = EmakiTrail(fixes)
    }

    private static func length(_ v: SIMD2<Double>) -> Double { (v.x * v.x + v.y * v.y).squareRoot() }

    /// Turning to the long axis loses the compass direction.
    private static func turned(_ points: [SIMD2<Double>]) -> [[Double]] {
        let middle = points.reduce(.zero, +) / Double(points.count), centered = points.map { $0 - middle }
        let xx = centered.reduce(0) { $0 + $1.x * $1.x }, yy = centered.reduce(0) { $0 + $1.y * $1.y }
        let angle = 0.5 * atan2(2 * centered.reduce(0) { $0 + $1.x * $1.y }, xx - yy), c = cos(angle), s = sin(angle)
        let level = centered.map { SIMD2($0.x * c + $0.y * s, $0.y * c - $0.x * s) }
        let across = (level.map(\.x).max() ?? 0) - (level.map(\.x).min() ?? 0)
        let down = (level.map(\.y).max() ?? 0) - (level.map(\.y).min() ?? 0), span = max(across, down)
        return level.map { span > 0 ? [$0.x / span, $0.y / span] : [0, 0] }
    }

    private static func lingering(_ times: [Double]) -> [Double] {
        let spent = times.indices.map { step in
            let before = max(step - 1, 0), after = min(step + 1, times.count - 1)
            return max(0.001, (times[after] - times[before]) / Double(after - before))
        }
        let usual = spent.sorted()[spent.count / 2]
        return spent.map { EmakiMath.clamp($0 / usual, 0.4, 4) }
    }

    private static func outline(_ heights: [Double]) -> [Double]? {
        guard let low = heights.min(), let high = heights.max(), (high - low).isFinite, high - low >= 5 else { return nil }
        return (0...64).map { (heights[$0 * (heights.count - 1) / 64] - low) / (high - low) }
    }
}

// MARK: - To be kept

extension EmakiLine {
    /// Raise this with any change to what a route becomes. Those that were kept are then read from the database again.
    static let version = 1

    struct Numbers: Codable {
        let route, dwell: Data
        let profile: Data?
        let trail: EmakiTrail.Numbers
    }

    var numbers: Numbers {
        .init(route: Data(numbers: route.flatMap(\.self)), dwell: Data(numbers: dwell), profile: profile.map { Data(numbers: $0) }, trail: trail.numbers)
    }

    /// Nil when something is missing.
    init?(_ numbers: Numbers) {
        let flat: [Double] = numbers.route.numbers()
        dwell = numbers.dwell.numbers()
        profile = numbers.profile?.numbers()
        guard flat.count == (Self.steps + 1) * 2, dwell.count == Self.steps + 1, profile.map({ $0.count == 65 }) ?? true else { return nil }
        route = stride(from: 0, to: flat.count, by: 2).map { [flat[$0], flat[$0 + 1]] }
        trail = EmakiTrail(numbers.trail)
    }
}
