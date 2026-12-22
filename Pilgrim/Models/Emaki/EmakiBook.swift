import Foundation

/// Every moon since the first walk, each with its scene decided.
struct EmakiBook: Sendable {
    struct Leaf: Equatable, Sendable {
        let moon: Int
        /// What was decided for it. Once the moon has ended this stays, whatever is archived later.
        fileprivate(set) var decided: EmakiLedger.Entry
        /// Where this moon's walks sit in `walks`.
        let range: Range<Int>
        let isFinished: Bool

        var scene: EmakiSceneKind { decided.scene }
        var visitor: EmakiVisitor? { decided.visitor }
    }

    /// In order of time.
    let walks: [EmakiWalk]
    /// Oldest first, moons without walks included.
    private(set) var leaves: [Leaf] = []
    /// The one given, with every moon that has ended since.
    private(set) var ledger: EmakiLedger

    /// The walks with a place for each. Only the sky may be read from them.
    private let skies: [EmakiWalk]
    private let suns: [Double]
    private let places: [Int?]
    private let wishes: EmakiWishes

    init(_ unordered: [EmakiWalk], ledger: EmakiLedger, wishes: EmakiWishes, now: Date) {
        walks = unordered.filter { $0.start <= now }.sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        skies = EmakiAlmanac.placed(walks)
        suns = EmakiAlmanac.sunHeights(skies)
        places = EmakiPlaces.numbered(walks)
        self.wishes = wishes
        self.ledger = ledger
        guard let first = walks.first else { return }
        var earlier: [EmakiAmounts] = [], scenes: [EmakiSceneKind] = [], seen: [EmakiAccent: Int] = [:], from = 0
        for moon in LunationCalendar.lunation(containing: first.start).index...LunationCalendar.lunation(containing: now).index {
            let end = LunationCalendar.lunation(at: moon).end
            let to = walks[from...].firstIndex { $0.start >= end } ?? walks.count, range = from..<to
            let amounts = EmakiAmounts(Array(walks[range]), suns: Array(suns[range]))
            let visitors = EmakiVisitorChoice.visitors(Array(walks[..<to]), suns: Array(suns[..<to]), from: from)
            var leaf: Leaf
            if let settled = ledger[moon], settled.walks >= range.count {
                leaf = Leaf(moon: moon, decided: settled, range: range, isFinished: now >= end)
                // It leaves with the walk it came for, and no other takes its place.
                if let visitor = settled.visitor, !visitors.contains(visitor) { leaf.decided.visitor = nil }
            } else {
                let scene = amounts.scene(after: earlier, last: scenes)
                leaf = Leaf(moon: moon, decided: decision(scene, visitors.first, range), range: range, isFinished: now >= end)
                let month = month(leaf) { _ in nil }, due = EmakiAccent.due(in: month, scene: scene)
                leaf.decided.leftOut = due.subtracting(EmakiAccent.kept(due, seen: seen))
                if scene == .tree { leaf.decided.tree = tree(leaf, month) }
                if leaf.isFinished { self.ledger[moon] = leaf.decided }
            }
            leaves.append(leaf)
            for accent in EmakiAccent.due(in: month(leaf, colors: { _ in nil }), scene: leaf.scene) { seen[accent, default: 0] += 1 }
            if !range.isEmpty {
                earlier.append(amounts)
                scenes.append(leaf.scene)
            }
            from = to
        }
    }

    private func decision(_ scene: EmakiSceneKind, _ visitor: EmakiVisitor?, _ range: Range<Int>) -> EmakiLedger.Entry {
        EmakiLedger.Entry(
            scene: scene, visitor: visitor, walks: range.count, brush: EmakiPainter.brush,
            sun: Self.sun(Array(suns[range]), in: scene).rounded(.down), isSouthern: isSouthern(skies[range]))
    }

    /// Rolled by the moon and not by the brush, whose rolls shift with the number of hills, and archiving adds hills.
    private func tree(_ leaf: Leaf, _ month: EmakiMonth) -> EmakiTree {
        let marks = EmakiMarks(trimmed(month, leaf).walks), roll = EmakiRandom(leaf.moon * 31 + 79)
        // Only one kind can turn red or blossom, even when the mark is given long after the moon ended.
        if let decided = leaf.decided.tree, !marks.hasRedTree, !marks.hasBlossom { return decided }
        return GreatTree.kind(on: month.dayOfYear, marks: marks, roll: roll())
    }

    private func trimmed(_ month: EmakiMonth, _ leaf: Leaf) -> EmakiMonth {
        let due = EmakiAccent.due(in: month, scene: leaf.scene)
        return month.without(due.subtracting(EmakiAccent.kept(due.subtracting(leaf.decided.leftOut), seen: [:])))
    }

    /// The ids behind the owners in a painting of this moon: `.walk(n)` is `kept[n]`, `.released(n)` is `released[n]`.
    func people(of leaf: Leaf) -> (kept: [EmakiWalk], released: [EmakiWalk]) {
        (walks[leaf.range].filter { !$0.isReleased }, walks[leaf.range].filter(\.isReleased))
    }

    /// Everything the painter needs. `colors` gives two colors for a photo, or nil when it is gone.
    func composition(of leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiComposition {
        let all = month(leaf, colors: colors), lunation = LunationCalendar.lunation(at: leaf.moon)
        var month = trimmed(all, leaf)
        month.rule = rule(skies[leaf.range], lunation)
        month.supermoon = EmakiAlmanac.isSupermoon(lunation)
        if leaf.scene == .tree { month.tree = tree(leaf, all) }
        let hemisphere: Hemisphere = leaf.decided.isSouthern ? .southern : .northern
        if let turning = walks[leaf.range].lazy.compactMap({ TurningDayService.turning(for: $0.start, hemisphere: hemisphere) }).first {
            month.winterSolstice = turning == .winterSolstice
            month.turningPigment = EmakiAlmanac.turningColor(turning).map { color in
                let ink = EmakiInk.matching(red: color[0], green: color[1], blue: color[2])
                return [ink.x, ink.y, ink.z]
            }
        }
        if let zodiac = wishes.zodiac {
            month.element = EmakiAlmanac.element(Array(walks[leaf.range]), zodiac)
            month.sign = EmakiAlmanac.sign(lunation, zodiac)
        }
        return EmakiComposition(scene: leaf.scene, month: month)
    }

    /// Without what takes long to look up and decides nothing: eclipses, solstices, the zodiac and the like.
    private func month(_ leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiMonth {
        let lunation = LunationCalendar.lunation(at: leaf.moon), mine = leaf.range.map { (walk: walks[$0], sun: suns[$0], place: places[$0]) }
        let kept = mine.filter { !$0.walk.isReleased }, released = mine.filter(\.walk.isReleased)
        let longitude = skies[..<leaf.range.upperBound].last?.longitude, lake = returningLake(leaf, kept.map(\.place))
        return EmakiMonth(
            id: leaf.moon,
            dayOfYear: EmakiAlmanac.dayOfYear(lunation, longitude: longitude, isSouthern: leaf.decided.isSouthern),
            sunElevation: leaf.decided.sun,
            temperature: Self.middle(kept.compactMap(\.walk.temperature)) ?? 15,
            humidity: Self.middle(kept.compactMap(\.walk.humidity)).map { $0 <= 1 ? $0 * 100 : $0 } ?? 60,
            visits: lake?.visits ?? 0, returningWalk: lake?.walk,
            rule: nil,
            visitor: leaf.visitor,
            meteors: leaf.range.contains { EmakiAlmanac.hasMeteors(skies[$0], sun: suns[$0]) },
            supermoon: false, winterSolstice: false, turningPigment: nil, element: nil, sign: nil, tree: nil,
            walks: kept.enumerated().map { index, each in
                Self.painted(each.walk, at: index, sun: each.sun, place: each.place, colors: colors)
            },
            released: released.map { .init(km: $0.walk.km, sunElevation: $0.sun) })
    }

    private static func painted(
        _ walk: EmakiWalk, at index: Int, sun: Double, place: Int?, colors: (String) -> [[Double]]?
    ) -> EmakiMonth.Walk {
        let condition: EmakiWeather = switch walk.condition {
        case .overcast, .fog, .haze: .overcast
        case .lightRain, .heavyRain, .thunderstorm: .rain
        case .snow: .snow
        case .wind: .wind
        case .clear, .partlyCloudy, nil: .clear
        }
        return EmakiMonth.Walk(
            index: index, km: walk.km, climb: walk.climb, sitMinutes: walk.sitMinutes, talkMinutes: walk.talkMinutes,
            photos: walk.photos.compactMap(colors), condition: condition, windSpeed: walk.windSpeed ?? 0, sunElevation: sun,
            dwell: walk.line?.dwell ?? [], route: walk.line?.route ?? [], profile: walk.line?.profile, mark: walk.mark,
            seekArrivals: walk.seekArrivals, honorArrival: walk.honorArrival, waypoints: walk.waypoints, place: place)
    }

    /// The place walked most by the end of this moon, among those walked in it, and the newest walk there.
    private func returningLake(_ leaf: Leaf, _ kept: [Int?]) -> (walk: Int, visits: Int)? {
        let visits = Dictionary(grouping: places[..<leaf.range.upperBound].compactMap(\.self), by: \.self).mapValues(\.count)
        let mine = kept.enumerated().compactMap { index, place in place.map { (walk: index, visits: visits[$0] ?? 0) } }
        return mine.max { ($0.visits, $0.walk) < ($1.visits, $1.walk) }
    }

    private func rule(_ sky: ArraySlice<EmakiWalk>, _ lunation: Lunation) -> EmakiRule? {
        guard let last = sky.last else { return .noWalks }
        if sky.contains(where: EmakiAlmanac.isEclipsed) { return .eclipse }
        return EmakiAlmanac.isBlueMoon(lunation, longitude: last.longitude) ? .blueMoon : nil
    }

    /// Where most of these walks were.
    private func isSouthern(_ walks: ArraySlice<EmakiWalk>) -> Bool {
        let latitudes = walks.compactMap(\.latitude), south = latitudes.count { $0 < 0 }
        return latitudes.isEmpty ? wishes.hemisphere == .southern : south * 2 > latitudes.count
    }

    /// The middle height of the month's sun. A night of lanterns is always dark.
    private static func sun(_ heights: [Double], in scene: EmakiSceneKind) -> Double {
        let night = scene == .lanterns ? middle(heights.filter { $0 < EmakiAlmanac.night }) : nil
        return night ?? middle(heights) ?? -14
    }

    private static func middle(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.sorted()[values.count / 2] }
}
