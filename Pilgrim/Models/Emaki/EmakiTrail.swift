import Foundation

/// The ground a walk covered, in squares of about 50 meters.
struct EmakiTrail: Equatable, Sendable {
    static let metersPerDegree = 111_320.0
    private static let size = 50.0

    private struct Square: Hashable { var row, column: Int32 }

    private var covered: Set<Square> = []
    /// `covered` and everything within about 50 meters of it.
    private var nearby: Set<Square> = []
    private var south = 90.0, north = -90.0

    init(_ fixes: [EmakiFix]) {
        for (a, b) in zip(fixes, fixes.dropFirst()) {
            var east = b.longitude - a.longitude
            if abs(east) > 180 { east -= east > 0 ? 360 : -360 }
            let up = b.latitude - a.latitude, narrowing = cos(a.latitude * .pi / 180)
            let meters = hypot(up, east * narrowing) * Self.metersPerDegree
            // Fixes far apart are joined, but a lost signal must not draw a thousand squares.
            let steps = Int(min(200, max(1, (meters / 25).rounded(.up))))
            for step in 0..<steps {
                let share = Double(step) / Double(steps)
                cover(latitude: a.latitude + up * share, longitude: a.longitude + east * share)
            }
        }
    }

    private mutating func cover(latitude: Double, longitude: Double) {
        guard covered.insert(Self.square(latitude, longitude)).inserted else { return }
        south = min(south, latitude)
        north = max(north, latitude)
        let up = Self.size / Self.metersPerDegree, across = up / max(0.01, cos(latitude * .pi / 180))
        for row in -1...1 {
            for column in -1...1 {
                nearby.insert(Self.square(latitude + Double(row) * up, longitude + Double(column) * across))
            }
        }
    }

    /// Each row measures its own width, so two walks always use the same squares.
    private static func square(_ latitude: Double, _ longitude: Double) -> Square {
        let row = (latitude * metersPerDegree / size).rounded(.down)
        let width = max(0.01, cos(row * size / metersPerDegree * .pi / 180))
        return Square(row: Int32(row), column: Int32((longitude * metersPerDegree * width / size).rounded(.down)))
    }

    /// The part of each walk that lies along the other, whichever is less. From 0 to 1.
    func shared(with other: EmakiTrail) -> Double {
        guard !covered.isEmpty, !other.covered.isEmpty, south <= other.north + 0.001, other.south <= north + 0.001 else { return 0 }
        let mine = Double(covered.count { other.nearby.contains($0) }) / Double(covered.count)
        guard mine >= 0.6 else { return mine }
        return min(mine, Double(other.covered.count { nearby.contains($0) }) / Double(other.covered.count))
    }
}

// MARK: - To be kept

extension EmakiTrail {
    struct Numbers: Codable {
        let covered, nearby: Data
        let south, north: Double
    }

    var numbers: Numbers { .init(covered: Data(numbers: Array(covered)), nearby: Data(numbers: Array(nearby)), south: south, north: north) }

    init(_ numbers: Numbers) {
        (covered, nearby) = (Set(numbers.covered.numbers()), Set(numbers.nearby.numbers()))
        (south, north) = (numbers.south, numbers.north)
    }
}

/// Numbers one after the other. Taken apart one by one, hundreds of routes would take as long as reading them from the database.
extension Data {
    init<Number: BitwiseCopyable>(numbers: [Number]) { self = numbers.withUnsafeBytes { Data($0) } }

    func numbers<Number: BitwiseCopyable>() -> [Number] {
        let size = MemoryLayout<Number>.stride
        return Array(unsafeUninitializedCapacity: count / size) { place, filled in filled = copyBytes(to: place) / size }
    }
}
