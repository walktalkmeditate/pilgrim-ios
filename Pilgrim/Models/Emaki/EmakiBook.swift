import Foundation

/// Every moon since the first walk, each with its scene decided.
struct EmakiBook: Sendable {
    struct Leaf: Equatable, Sendable {
        let moon: Int
        let scene: EmakiSceneKind
        let visitor: EmakiVisitor?
        /// Where this moon's walks sit in `walks`.
        let range: Range<Int>
        let isFinished: Bool
    }

    /// In order of time.
    let walks: [EmakiWalk]
    /// Oldest first, moons without walks included.
    private(set) var leaves: [Leaf] = []
    /// The one given, with every moon that has ended since.
    private(set) var ledger: EmakiLedger

    private let suns: [Double]
    private let places: [Int?]
    private let wishes: EmakiWishes

    init(_ unordered: [EmakiWalk], ledger: EmakiLedger, wishes: EmakiWishes, now: Date) {
        walks = unordered.filter { $0.start <= now }.sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        suns = EmakiAlmanac.sunHeights(walks)
        places = EmakiPlaces.numbered(walks)
        self.wishes = wishes
        self.ledger = ledger
        guard let first = walks.first else { return }
        var earlier: [EmakiAmounts] = [], scenes: [EmakiSceneKind] = [], from = 0
        for moon in LunationCalendar.lunation(containing: first.start).index...LunationCalendar.lunation(containing: now).index {
            let lunation = LunationCalendar.lunation(at: moon)
            let to = walks[from...].firstIndex { $0.start >= lunation.end } ?? walks.count, range = from..<to
            let amounts = EmakiAmounts(Array(walks[range]), suns: Array(suns[range])), isFinished = now >= lunation.end
            var visitor = EmakiVisitorChoice.visitor(Array(walks[..<to]), suns: Array(suns[..<to]), from: from)?.visitor
            var scene = amounts.scene(after: earlier, last: scenes)
            if let settled = ledger[moon], settled.walks >= range.count {
                scene = settled.scene
                // Archiving may send a visitor away, but never brings another.
                if visitor != settled.visitor { visitor = nil }
            } else if isFinished {
                self.ledger[moon] = .init(scene: scene, visitor: visitor, walks: range.count, brush: EmakiPainter.brush)
            }
            leaves.append(Leaf(moon: moon, scene: scene, visitor: visitor, range: range, isFinished: isFinished))
            if !range.isEmpty {
                earlier.append(amounts)
                scenes.append(scene)
            }
            from = to
        }
    }

    /// The ids behind the owners in a painting of this moon: `.walk(n)` is `kept[n]`, `.released(n)` is `released[n]`.
    func people(of leaf: Leaf) -> (kept: [EmakiWalk], released: [EmakiWalk]) {
        (walks[leaf.range].filter { !$0.isReleased }, walks[leaf.range].filter(\.isReleased))
    }

    /// Everything the painter needs. `colors` gives two colors for a photo, or nil when it is gone.
    func composition(of leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiComposition {
        var seen: [EmakiAccent: Int] = [:]
        for earlier in leaves where earlier.moon < leaf.moon {
            for accent in EmakiAccent.due(in: month(earlier) { _ in nil }, scene: earlier.scene) { seen[accent, default: 0] += 1 }
        }
        let all = month(leaf, colors: colors), due = EmakiAccent.due(in: all, scene: leaf.scene)
        var month = all.without(due.subtracting(EmakiAccent.kept(due, seen: seen)))
        if leaf.scene == .tree {
            // From the moon alone, so that archiving a walk never turns a pine into a willow.
            let roll = EmakiRandom(leaf.moon * 31 + 79)
            month.tree = GreatTree.kind(on: month.dayOfYear, marks: EmakiMarks(month.walks), roll: roll())
        }
        return EmakiComposition(scene: leaf.scene, month: month)
    }

    private func month(_ leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiMonth {
        let lunation = LunationCalendar.lunation(at: leaf.moon), mine = leaf.range.map { (walk: walks[$0], sun: suns[$0], place: places[$0]) }
        let kept = mine.filter { !$0.walk.isReleased }, released = mine.filter(\.walk.isReleased), heights = mine.map(\.sun)
        let here = kept.last { $0.walk.longitude != nil }?.walk ?? walks[..<leaf.range.upperBound].last { $0.longitude != nil }
        let turning = kept.lazy.compactMap { self.turning(on: $0.walk) }.first, lake = returningLake(leaf, kept.map(\.place))
        return EmakiMonth(
            id: leaf.moon,
            dayOfYear: EmakiAlmanac.dayOfYear(lunation, longitude: here?.longitude, isSouthern: isSouthern(kept.map(\.walk))),
            sunElevation: Self.sun(heights, in: leaf.scene),
            temperature: Self.middle(kept.compactMap(\.walk.temperature)) ?? 15,
            humidity: Self.middle(kept.compactMap(\.walk.humidity)).map { $0 <= 1 ? $0 * 100 : $0 } ?? 60,
            visits: lake?.visits ?? 0, returningWalk: lake?.walk,
            rule: rule(kept.map(\.walk), isEmpty: mine.isEmpty, lunation, longitude: here?.longitude),
            visitor: leaf.visitor,
            meteors: kept.contains { EmakiAlmanac.hasMeteors($0.walk, sun: $0.sun) },
            supermoon: EmakiAlmanac.isSupermoon(lunation), winterSolstice: turning == .winterSolstice,
            turningPigment: turning.flatMap(EmakiAlmanac.turningColor).map { let ink = EmakiInk.matching(red: $0[0], green: $0[1], blue: $0[2]); return [ink.x, ink.y, ink.z] },
            element: wishes.zodiac.flatMap { EmakiAlmanac.element(mine.map(\.walk), $0) },
            sign: wishes.zodiac.flatMap { EmakiAlmanac.sign(lunation, $0) }, tree: nil,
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

    private func rule(_ kept: [EmakiWalk], isEmpty: Bool, _ lunation: Lunation, longitude: Double?) -> EmakiRule? {
        if isEmpty { return .noWalks }
        if kept.contains(where: EmakiAlmanac.isEclipsed) { return .eclipse }
        return EmakiAlmanac.isBlueMoon(lunation, longitude: longitude) ? .blueMoon : nil
    }

    private func turning(on walk: EmakiWalk) -> SeasonalMarker? {
        TurningDayService.turning(for: walk.start, hemisphere: isSouthern([walk]) ? .southern : .northern)
    }

    /// Where most of these walks were.
    private func isSouthern(_ walks: [EmakiWalk]) -> Bool {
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
