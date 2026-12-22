import CoreLocation
import Foundation

/// The animal that comes for the month's most unusual walk.
enum EmakiVisitorChoice {
    static let fewestWalks = 10

    private struct Measure {
        let visitor: EmakiVisitor
        /// Smaller amounts are never unusual.
        let least: Double
        /// Nil when the walk has nothing to measure.
        let amount: (EmakiWalk, _ sun: Double) -> Double?
    }

    private static let measures = [
        Measure(visitor: .owl, least: 1) { walk, sun in
            guard sun < EmakiAlmanac.night, let longitude = walk.longitude else { return nil }
            // Nights run from noon to noon, so 1 a.m. is later than 11 p.m.
            let late = (EmakiAlmanac.hour(of: walk.start, at: longitude) + 12).truncatingRemainder(dividingBy: 24)
            return late < 15 ? late : nil
        },
        Measure(visitor: .hare, least: 1) { walk, _ in
            guard let longitude = walk.longitude else { return nil }
            let hour = EmakiAlmanac.hour(of: walk.start, at: longitude)
            return (3..<8).contains(hour) ? 9 - hour : nil
        },
        Measure(visitor: .crane, least: 5) { walk, _ in walk.sitMinutes },
        Measure(visitor: .goose, least: 2) { walk, _ in walk.km },
        Measure(visitor: .goat, least: 30) { walk, _ in walk.climb },
        Measure(visitor: .crow, least: 5) { walk, _ in walk.talkMinutes },
        Measure(visitor: .frog, least: 1) { walk, _ in
            switch walk.condition {
            case .lightRain: 1
            case .heavyRain: 2
            case .thunderstorm: 3
            default: nil
            }
        },
        Measure(visitor: .fox, least: 1) { walk, _ in walk.condition == .snow ? 1 : nil },
        Measure(visitor: .kite, least: 5) { walk, _ in walk.windSpeed },
        // Counted from where heat and cold begin to be felt, so that they can be compared by proportion.
        Measure(visitor: .dragonfly, least: 5) { walk, _ in walk.temperature.map { $0 - 20 } },
        Measure(visitor: .deer, least: 5) { walk, _ in walk.temperature.map { 10 - $0 } }
    ]

    /// Every animal with a reason to come and its walk, the strongest first. `walks`, `skies` and `suns` run from the walker's first walk to
    /// the last one of the moon; the moon's own begin at `first`.
    static func visitors(_ walks: [EmakiWalk], skies: [EmakiWalk], suns: [Double], from first: Int) -> [(visitor: EmakiVisitor, walk: Int)] {
        var records = [Double?](repeating: nil, count: measures.count), reasons: [(visitor: EmakiVisitor, walk: Int, strength: Double)] = []
        func offer(_ visitor: EmakiVisitor, _ walk: Int, _ strength: Double) {
            guard strength > 1 else { return }
            // Of two equal reasons the earlier walk's wins.
            reasons.insert((visitor, walk, strength), at: reasons.firstIndex { $0.strength < strength } ?? reasons.count)
        }
        for (index, walk) in walks.enumerated() {
            let mayBring = index >= first && index >= fewestWalks && !walk.isReleased
            for (number, measure) in measures.enumerated() {
                guard let amount = measure.amount(skies[index], suns[index]), amount >= measure.least else { continue }
                // The first of its kind counts as half again as much as nothing.
                if mayBring { offer(measure.visitor, index, records[number].map { amount / $0 } ?? 1.5) }
                records[number] = max(records[number] ?? amount, amount)
            }
            if mayBring, let far = distanceToNearest(walk, among: walks[..<index]), far > 50 { offer(.turtle, index, far / 50) }
        }
        return reasons.map { ($0.visitor, $0.walk) }
    }

    private static func distanceToNearest(_ walk: EmakiWalk, among earlier: ArraySlice<EmakiWalk>) -> Double? {
        guard let here = walk.place else { return nil }
        return earlier.compactMap(\.place).map { here.distance(from: $0) / 1000 }.min()
    }
}

private extension EmakiWalk {
    var place: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }
}
