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

    /// The walks with a location for each. Only the sky may be read from them.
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
            let lunation = LunationCalendar.lunation(at: moon), end = lunation.end
            let to = walks[from...].firstIndex { $0.start >= end } ?? walks.count, range = from..<to
            let amounts = EmakiAmounts(Array(walks[range]), suns: Array(suns[range]))
            var leaf: Leaf
            if let settled = ledger[moon], settled.seats(all: walks[range]) {
                leaf = Leaf(moon: moon, decided: settled, range: range, isFinished: now >= end)
                // It leaves with the walk it came for, and no other takes its place.
                if !walks[range].contains(where: { $0.id == settled.visitorWalk && !$0.isReleased }) { leaf.decided.visitor = nil }
            } else {
                let scene = amounts.scene(after: earlier, last: scenes)
                leaf = Leaf(moon: moon, decided: decision(scene, range, lunation), range: range, isFinished: now >= end)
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

    /// Whether the sun was well under the horizon halfway through.
    func isDark(_ index: Int) -> Bool { suns[index] < EmakiAlmanac.night }

    /// How high the sun stood halfway through.
    func sun(of index: Int) -> Double { suns[index] }

    /// A number for the place of a walk, the same for all that went the same way. Nil without a route.
    func place(of index: Int) -> Int? { places[index] }

    /// For each walk, how often its place had been walked by then, itself included.
    var visitsSoFar: [Int] {
        var counts: [Int: Int] = [:]
        return places.map { place in
            guard let place else { return 1 }
            counts[place, default: 0] += 1
            return counts[place] ?? 1
        }
    }

    /// Everything about a moon that could look different once some of its walks, or of the walks before it, are archived.
    private func decision(_ scene: EmakiSceneKind, _ range: Range<Int>, _ lunation: Lunation) -> EmakiLedger.Entry {
        let until = ..<range.upperBound, sun = Self.sun(Array(suns[range]), in: scene).rounded(.down)
        let visitor = EmakiVisitorChoice.visitors(
            Array(walks[until]), skies: Array(skies[until]), suns: Array(suns[until]), from: range.lowerBound).first
        let lakes = lakes(in: range), visits = Dictionary(grouping: places[until].compactMap(\.self), by: \.self).mapValues(\.count)
        func often(_ index: Int) -> Int { places[index].flatMap { visits[$0] } ?? 0 }
        let home = range.filter { places[$0] != nil }.max { (often($0), $0) < (often($1), $1) }
        return EmakiLedger.Entry(
            scene: scene, visitor: visitor?.visitor, visitorWalk: visitor.map { walks[$0.walk].id },
            walks: range.map { .init(id: walks[$0].id, isDark: suns[$0] < EmakiAlmanac.night, place: lakes[$0]) },
            brush: EmakiPainter.brush, sun: sun, isSouthern: isSouthern(skies[range]), rule: rule(skies[range], lunation),
            // By day nobody would see them.
            meteors: EmakiLight.at(sun: sun).stars > 0 && range.contains { EmakiAlmanac.hasMeteors(skies[$0], sun: suns[$0]) },
            home: home.flatMap { lakes[$0] }, visits: home.map(often) ?? 0)
    }

    /// A number for the lake of each walk that has not been archived, counting up to the lake of the newest walk.
    private func lakes(in range: Range<Int>) -> [Int: Int] {
        let kept = range.filter { !walks[$0].isReleased }
        // Without a trail a walk shares with nobody.
        let newest = kept.map { index in places[index].flatMap { place in kept.last { places[$0] == place } } ?? index }
        let order = Set(newest).sorted()
        return Dictionary(uniqueKeysWithValues: zip(kept, newest).map { ($0, order.firstIndex(of: $1) ?? 0) })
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
        month.rule = leaf.range.isEmpty ? .noWalks : leaf.decided.rule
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
        let lunation = LunationCalendar.lunation(at: leaf.moon), decided = leaf.decided
        let seats = decided.walks.filter { $0.place != nil }, people = people(of: leaf)
        let kept = people.kept.map { walk in (walk: walk, seat: seats.firstIndex { $0.id == walk.id }) }
        func height(_ walk: EmakiWalk) -> Double { decided.walks.contains { $0.id == walk.id && $0.isDark } ? -12 : 12 }
        let home = decided.home.flatMap { home in kept.lastIndex { $0.seat.map { seats[$0].place } == home } }
        return EmakiMonth(
            id: leaf.moon,
            dayOfYear: EmakiAlmanac.dayOfYear(lunation, isSouthern: decided.isSouthern),
            sunElevation: decided.sun,
            temperature: Self.middle(kept.compactMap(\.walk.temperature)) ?? 15,
            humidity: Self.middle(kept.compactMap(\.walk.humidity)).map { $0 <= 1 ? $0 * 100 : $0 } ?? 60,
            visits: home == nil ? 0 : decided.visits, returningWalk: home,
            rule: nil,
            visitor: leaf.visitor, visitorWalk: people.kept.firstIndex { $0.id == decided.visitorWalk },
            meteors: decided.meteors,
            supermoon: false, winterSolstice: false, turningPigment: nil, element: nil, sign: nil, tree: nil,
            walks: kept.enumerated().map { index, each in
                var walk = Self.painted(each.walk, at: index, sun: height(each.walk), colors: colors)
                (walk.seat, walk.place) = (each.seat, each.seat.flatMap { seats[$0].place })
                return walk
            },
            released: people.released.map { .init(km: $0.km, sunElevation: height($0)) },
            seats: seats.count, places: (seats.compactMap(\.place).max() ?? -1) + 1)
    }

    static func painted(
        _ walk: EmakiWalk, at index: Int, sun: Double, colors: (String) -> [[Double]]?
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
            seekArrivals: walk.seekArrivals, honorArrival: walk.honorArrival, waypoints: walk.waypoints)
    }

    private func rule(_ sky: ArraySlice<EmakiWalk>, _ lunation: Lunation) -> EmakiRule? {
        guard let last = sky.last else { return nil }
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
