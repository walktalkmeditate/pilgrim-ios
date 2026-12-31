import Foundation

/// A lake that is held sends out rings, and one after another the walks from the same place answer.
struct InkEcho: Equatable {
    /// Longer than a touch that opens the walk.
    static let patience = 0.45

    let count: Int
    private var seconds = 0.0, rings = 0
    private(set) var answered = 0

    init(count: Int) { self.count = count }

    /// All of them within eight seconds, however many there are.
    private var pause: Double { min(0.34, 8 / Double(max(count, 1))) }

    /// Whether another ring goes out now, and who answers.
    mutating func pass(_ seconds: Double) -> (hasRing: Bool, answers: Range<Int>) {
        self.seconds += seconds
        let due = Int(self.seconds / 1.05) + 1, hasRing = due > rings, before = answered
        rings = due
        answered = max(before, min(count, Int(((self.seconds - 0.65) / pause).rounded(.down)) + 1))
        return (hasRing, before..<answered)
    }
}

extension InkLand {
    /// The water under a finger, or the words that belong to it. `reach` is what a finger needs.
    func water(x: Double, up: Double, reach: Double) -> Place? {
        let wet = places.indices.filter { places[$0].hasWater }
        let water = wet.first { index in
            let place = places[index]
            return hypot((x - place.x) / max(reach, place.width * 0.55), (up - place.up) / max(reach * 0.8, place.half)) < 1
        }
        return (water ?? wet.first { words[$0].left...words[$0].right ~= x && words[$0].bottom - 10...words[$0].top + 10 ~= up }).map { places[$0] }
    }

    /// The other walks from the same place, the nearest first.
    func others(like place: Place) -> [Place] {
        guard let home = place.home else { return [] }
        return places.filter { $0.home == home && $0.hasWater && $0.walk.id != place.walk.id }.sorted { abs($0.up - place.up) < abs($1.up - place.up) }
    }

    /// The next older one, and after the oldest the newest again.
    func next(after place: Place) -> Place? {
        let others = others(like: place).sorted { $0.up < $1.up }
        return others.last { $0.up < place.up } ?? others.last
    }
}
