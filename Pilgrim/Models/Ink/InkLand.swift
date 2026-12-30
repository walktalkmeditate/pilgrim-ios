import Foundation

/// The Journal as one piece of land: where every walk and every moon lies. No painting, no screen.
struct InkLand: Equatable, Sendable {
    /// One walk and its place. Heights count upward from the first walk, so a new one moves nothing.
    struct Place: Equatable, Sendable {
        let walk: EmakiWalk
        let moon: Int
        let x, up: Double
        /// A released walk has no route left, and a very short one never had a shape.
        let hasWater: Bool
        let width: Double
        /// Nil where it is left out, too.
        let intention: String?
        var trace: InkTrace?
        var visits = 1
        /// Set out on a solstice or an equinox, as it is called where they walked.
        var turning: SeasonalMarker?
        /// The same number for all walks that went the same way.
        var home: Int?
        /// How much of the page's height the water takes, up and down from its middle.
        var half: Double { hasWater ? width * 0.39 : 0 }
        var isLeft: Bool { x < 500 }
    }

    struct Moon: Equatable, Sendable {
        let index: Int
        let foot, top: Double
        /// The newest moon is still being walked, and lies under the sky of Path.
        let hasSky: Bool
        let dayOfYear, sunElevation: Double
        let isSouthern: Bool
        /// Seldom: the moon had an eclipse, or was the second in its month.
        var rule: EmakiRule?

        /// Where its name stands.
        var title: Double { hasSky ? top - 205 : top - 150 }
        var isMoonLeft: Bool { index.isMultiple(of: 2) == false }
        /// The trail keeps to the other side of the moon.
        var pass: InkPage.Pass { .init(up: top - 240, x: isMoonLeft ? 742 : 262) }
    }

    /// The sun of a solstice or an equinox, and where its sign stands.
    struct Sun: Equatable, Sendable {
        let turning: SeasonalMarker
        let x, up, reach: Double
        /// Below the sun, on the free side of the trail.
        let sign: Words
    }

    /// Where the words about a walk or a moon stand, as wide as they usually are.
    struct Words: Equatable, Sendable { let left, right, top, bottom: Double }

    private enum Room {
        /// Under the first walk of all there is the house, and under that the bar.
        static let first = 864.0, foot = 180.0, water = 245.0, dot = 200.0
        /// From the last walk up to the top of its moon.
        static let sky = 760.0, noSky = 300.0
        static let emptyMoon = 660.0
        /// For each line of an intention.
        static let line = 24.0
        /// As tall as a tall screen. Under a single walk there would otherwise be nothing.
        static let least = 2500.0
        static let house = 556.0
    }

    /// Both oldest first.
    private(set) var moons: [Moon] = []
    private(set) var places: [Place] = []
    /// Those of the walks, then those of the moons, and last those of the house.
    private(set) var words: [Words] = []
    /// Oldest first.
    private(set) var suns: [Sun] = []
    /// Where it all began. Nil without a walk.
    private(set) var door: InkPage.Door?
    private var painted: [UUID: EmakiMonth.Walk] = [:]

    var height: Double { moons.last?.top ?? 0 }
    /// With a little land beyond the top, which shows behind the clock.
    var pageCount: Int { moons.isEmpty ? 0 : Int(((height + Self.headroom) / InkPage.height).rounded(.up)) }
    static let headroom = 600.0
    private var passes: [InkPage.Pass] { moons.filter(\.hasSky).map(\.pass) }
    /// The one the trail above the land may still feel.
    var lastPasses: [InkPage.Pass] { passes.filter { $0.up > height - InkPage.passReach - 200 } }

    /// `shared` are the walks with a page that can still be opened, and `colors` two colors for each photo that is still there.
    /// `stretch` makes room for larger words: twice the text needs more land, not smaller walks.
    init(_ book: EmakiBook, shared: Set<UUID> = [], colors: [String: [[Double]]] = [:], stretch: Double = 1) {
        let traces = InkTraces.all(in: book, shared: shared, colors: colors), visits = book.visitsSoFar
        var up = max(0, Room.least - Self.height(of: book, stretch: stretch)), waters = 0, dots = 0
        for leaf in book.leaves {
            let foot = moons.isEmpty ? 0 : up, isNewest = leaf.moon == book.leaves.last?.moon, lunation = LunationCalendar.lunation(at: leaf.moon)
            up += moons.isEmpty ? Room.first + Self.larger(stretch) : Room.foot
            for index in leaf.range {
                let walk = book.walks[index]
                let route = walk.isReleased ? nil : walk.line, room = Self.room(for: walk, stretch: stretch)
                let intention = Self.intention(of: walk, stretch: stretch)
                // Water takes turns with water, or a run of dots would push it all to one side.
                let left = (route == nil ? dots : waters).isMultiple(of: 2)
                places.append(Place(
                    walk: walk, moon: leaf.moon, x: left ? 218 : 782, up: up + room - (route == nil ? Room.dot : Room.water) * 0.45, hasWater: route != nil,
                    width: 185 + 85 * EmakiMath.clamp(walk.km / 12),
                    intention: intention, trace: traces[walk.id], visits: visits[index], turning: Self.turning(of: walk, isSouthern: leaf.decided.isSouthern),
                    home: book.place(of: index)))
                if route != nil { painted[walk.id] = EmakiBook.painted(walk, at: 0, sun: 12) { _ in nil } }
                if route == nil { dots += 1 } else { waters += 1 }
                up += room
            }
            up += Self.head(of: leaf, isNewest: isNewest, stretch: stretch)
            moons.append(Moon(
                index: leaf.moon, foot: foot, top: up, hasSky: !isNewest,
                dayOfYear: EmakiAlmanac.dayOfYear(lunation, isSouthern: leaf.decided.isSouthern),
                // Under an eclipse it is always night, or its copper moon would hang in a bright sky.
                sunElevation: leaf.decided.rule == .eclipse ? min(leaf.decided.sun, -16) : leaf.decided.sun, isSouthern: leaf.decided.isSouthern,
                rule: isNewest ? nil : leaf.decided.rule))
        }
        if let first = moons.first, !places.isEmpty {
            let up = Room.house + Self.larger(stretch), x = trail(at: up)
            // On the left, because the branch hangs on the right.
            door = InkPage.Door(x: x - 190, up: up, dayOfYear: first.dayOfYear)
        }
        suns = Self.suns(of: places)
        words = places.map { words(of: $0, stretch: stretch) }
        words += moons.map { moon in
            let (left, right) = !moon.hasSky ? (72.0, 430.0) : (moon.isMoonLeft ? (278, 640) : (360, 720))
            return Words(left: left, right: right, top: moon.title, bottom: moon.title - 120 * (1 + (stretch - 1) * 1.6))
        }
        if let door { words.append(Words(left: 270, right: 730, top: door.up - 95, bottom: 320)) }
    }

    /// Looking it up takes a while, and it can only be near the end of four months.
    private static func turning(of walk: EmakiWalk, isSouthern: Bool) -> SeasonalMarker? {
        let day = calendar.dateComponents([.month, .day], from: walk.start)
        guard (day.month ?? 0) % 3 == 0, (17...26).contains(day.day ?? 0) else { return nil }
        return TurningDayService.turning(for: walk.start, hemisphere: isSouthern ? .southern : .northern)
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// The sun stands still for three days, and only the first walk of them has it.
    private static func suns(of places: [Place]) -> [Sun] {
        zip([nil] + places.map(Optional.some), places).compactMap { before, place in
            guard let turning = place.turning else { return nil }
            // The walk before may have been on the same day of another year.
            if let before, before.turning == turning, place.walk.start.timeIntervalSince(before.walk.start) < 10 * 86_400 { return nil }
            let x = place.isLeft ? 1000.0 : 0, middle = place.isLeft ? 954.0 : 46, up = place.up + 52
            return Sun(turning: turning, x: x, up: up, reach: place.up - 30, sign: Words(left: middle - 28, right: middle + 28, top: up - 62, bottom: up - 172))
        }
    }

    /// The house and what is under it need this much more for larger words.
    private static func larger(_ stretch: Double) -> Double { (stretch - 1) * 220 }

    private func words(of place: Place, stretch: Double) -> Words {
        // Large words stand on two lines, and an intention on one or two of its own.
        let height = 48 + (stretch - 1) * 245 + Self.lines(of: place.intention) * 58
        if place.hasWater { return Words(left: place.x - 150, right: place.x + 150, top: place.up - 92, bottom: place.up - 92 - height) }
        let middle = wordsMiddle(of: place)
        return Words(left: middle - 130, right: middle + 130, top: place.up + height / 2, bottom: place.up - height / 2)
    }

    /// From the last walk of a moon up to its top. A name in large words needs more of it.
    private static func head(of leaf: EmakiBook.Leaf, isNewest: Bool, stretch: Double) -> Double {
        if isNewest { return Room.noSky * (1 + (stretch - 1) * 2.5) }
        return (leaf.range.isEmpty ? Room.emptyMoon - Room.foot : Room.sky) + (stretch - 1) * 600
    }

    /// In the largest text it would push everything else off the page. The opened walk has it.
    private static func intention(of walk: EmakiWalk, stretch: Double) -> String? { stretch > 1 || walk.isReleased ? nil : walk.intention }

    /// As it stands on the land, in one line or two.
    private static func lines(of intention: String?) -> Double { intention.map { $0.count > 18 ? 2 : 1 } ?? 0 }

    /// What a walk needs from the one below it.
    private static func room(for walk: EmakiWalk, stretch: Double) -> Double {
        (walk.isReleased || walk.line == nil ? Room.dot : Room.water) * stretch + lines(of: intention(of: walk, stretch: stretch)) * Room.line
    }

    private static func height(of book: EmakiBook, stretch: Double) -> Double {
        book.leaves.reduce(Room.first + larger(stretch) - Room.foot) { height, leaf in
            let walks = book.walks[leaf.range].reduce(0.0) { $0 + room(for: $1, stretch: stretch) }
            return height + Room.foot + walks + head(of: leaf, isNewest: leaf.moon == book.leaves.last?.moon, stretch: stretch)
        }
    }

    static func == (a: Self, b: Self) -> Bool { a.moons == b.moons && a.places == b.places }

    /// The walk that lies this high, give or take a little.
    func place(at up: Double, within reach: Double) -> Int? {
        // In order of height, so half of them can be left out each time.
        var low = 0, high = places.count
        while low < high {
            let middle = (low + high) / 2
            if places[middle].up < up - reach { low = middle + 1 } else { high = middle }
        }
        return low < places.count && places[low].up <= up + reach ? low : nil
    }

    /// How far across the page the trail is.
    func trail(at up: Double) -> Double { InkPage.trail(at: up, passes) }

    /// Under the water, or beside the trail where there is none, clear of its bends.
    func wordsMiddle(of place: Place) -> Double {
        if place.hasWater { return place.x }
        let bends = stride(from: -70.0, through: 70, by: 35).map { trail(at: place.up + $0) }
        return place.isLeft ? max((bends.min() ?? 500) - 200, 165) : min((bends.max() ?? 500) + 200, 835)
    }

    // MARK: - What stands beside a walk

    /// Across the trail from its walk, in the free land between what lies above and below. Nil where nothing would fit.
    private func mark(of index: Int, dayOfYear: Double) -> InkPage.Mark? {
        let place = places[index]
        guard let trace = place.trace else { return nil }
        let x: Double = place.isLeft ? 850 : 150, reach = 100.0
        var top = place.up + 130, foot = place.up - 165
        for near in max(0, index - 3)...min(places.count - 1, index + 3) where near != index {
            let other = places[near], words = words[near]
            var taken: [ClosedRange<Double>] = []
            if words.right > x - reach, words.left < x + reach { taken.append(words.bottom...words.top) }
            if other.hasWater, abs(other.x - x) < reach + other.width / 2 { taken.append(other.up - other.half...other.up + other.half) }
            for span in taken {
                if near > index { top = min(top, span.lowerBound - 14) } else { foot = max(foot, span.upperBound + 16) }
            }
        }
        let height = min(165, top - foot)
        guard height >= 60 else { return nil }
        return InkPage.Mark(x: x, base: foot, height: height, trace: trace, dayOfYear: dayOfYear, seed: Self.seed(of: place.walk))
    }

    // MARK: - What moves

    /// The water between two heights, as it is painted there.
    func waters(from bottom: Double, to top: Double) -> [InkPage.Water] {
        places.compactMap { place in
            guard place.up >= bottom, place.up < top, let walk = painted[place.walk.id] else { return nil }
            return .init(x: place.x, up: place.up, width: place.width, dayOfYear: 0, walk: walk)
        }
    }

    /// Lanterns between two heights, with the middle of their light and how far it reaches.
    func lanterns(from bottom: Double, to top: Double) -> [(x: Double, up: Double, radius: Double)] {
        places.indices.compactMap { index in
            guard places[index].up >= bottom, places[index].up < top, places[index].trace?.kind == .lantern, let mark = mark(of: index, dayOfYear: 0)
            else { return nil }
            return InkPage.lantern(of: mark)
        }
    }

    /// The season at a height, as a day of the northern year.
    func day(at up: Double) -> Double? { (moons.first { $0.top >= up } ?? moons.last)?.dayOfYear }

    /// Heights of the walks that followed somebody.
    var honored: [Double] { places.filter { $0.walk.isHonor && !$0.walk.isReleased }.map(\.up) }

    /// Only a real conversation puts birds in the air.
    private func birds(of index: Int) -> InkPage.Birds? {
        let place = places[index]
        guard place.walk.talkMinutes > 2 else { return nil }
        let middle = (words[index].left + words[index].right) / 2
        return InkPage.Birds(
            x: place.hasWater ? place.x + (place.isLeft ? 40 : -40) : middle, up: place.hasWater ? place.up + place.half + 34 : words[index].top + 40,
            minutes: min(place.walk.talkMinutes, 80), seed: Self.seed(of: place.walk))
    }

    static func seed(of walk: EmakiWalk) -> Int { Int(walk.id.uuid.0) << 8 | Int(walk.id.uuid.1) }

    /// How many years before the newest moon this one was, five at most. A new moon moves these borders on by one moon, and
    /// everything between them stays as it is.
    private func years(back moon: Moon) -> Int { min(5, Int(Double((moons.last?.index ?? moon.index) - moon.index) / 12.3683)) }

    /// The heights below which the land is a year older.
    private var turns: [Double] {
        zip(moons, moons.dropFirst()).flatMap { older, newer in Array(repeating: older.top, count: max(0, years(back: older) - years(back: newer))) }
    }

    /// The house stands on bare land, too.
    private var kept: [Words] { words + (door.map { [Words(left: $0.x - 130, right: $0.x + 130, top: $0.up + 190, bottom: $0.up - 20)] } ?? []) }

    /// How far a moon still lights the land at night, from the top of its sky.
    private static let moonlight = (above: 460.0, below: 960.0)

    // MARK: - Pages

    func page(_ number: Int, on paper: InkPaper) -> InkPage {
        let bottom = Double(number) * InkPage.height, top = bottom + InkPage.height
        func shows(_ up: Double, above: Double, below: Double) -> Bool { up + above > bottom && up - below < top }
        // Higher up is farther away.
        let near = moons.reversed().filter { $0.top + 460 > bottom && $0.foot - 460 < top }
        let days = Dictionary(uniqueKeysWithValues: near.map { ($0.index, $0.dayOfYear) })
        let beside = places.indices.filter { shows(places[$0].up, above: 420, below: 420) }
        let here = places.filter { shows($0.up, above: 200, below: 200) }, bare = kept, turns = turns
        let shining = suns.filter { shows($0.up, above: InkPage.Sun.light, below: InkPage.Sun.light) }
            .map { InkPage.Sun(turning: $0.turning, x: $0.x, up: $0.up, reach: $0.reach) }
        return InkPage(
            number: number, paper: paper,
            skies: near.filter { $0.hasSky && shows($0.top, above: Self.moonlight.above, below: Self.moonlight.below) }.map {
                .init(moon: $0.index, top: $0.top, dayOfYear: $0.dayOfYear, sunElevation: $0.sunElevation, isMoonLeft: $0.isMoonLeft, isEclipsed: $0.rule == .eclipse)
            },
            hills: near.flatMap { InkHills.of($0, words: bare) }.filter { shows($0.base, above: $0.height * 1.5, below: $0.height * 0.6 + 40) },
            waters: here.compactMap { place in
                guard let walk = painted[place.walk.id], let day = days[place.moon] else { return nil }
                return .init(
                    x: place.x, up: place.up, width: place.width, dayOfYear: day, walk: walk, visits: place.visits,
                    isMirror: place.walk.sitMinutes >= 5)
            },
            passes: passes.filter { shows($0.up, above: InkPage.passReach + 120, below: InkPage.passReach + 120) },
            trailFrom: max(door?.bend ?? 0, bottom - 120), trailTo: min(height + 600, top + 120),
            dots: here.map(\.up).filter { shows($0, above: 20, below: 20) },
            marks: beside.reversed().compactMap { index in days[places[index].moon].flatMap { mark(of: index, dayOfYear: $0) } }
                .filter { shows($0.base, above: $0.height * 1.6 + 20, below: 60) },
            birds: beside.reversed().compactMap(birds).filter { shows($0.up, above: 300, below: 300) },
            door: door.flatMap { shows($0.up, above: 280, below: 100) ? $0 : nil },
            rares: near.compactMap { moon in
                moon.rule.flatMap { $0 == .noWalks ? nil : InkPage.Rare(rule: $0, foot: moon.foot, top: moon.top) }
            },
            years: turns.count { $0 >= top + 2 * InkPage.turnReach },
            turns: turns.filter { $0 < top + 2 * InkPage.turnReach && $0 > bottom - 2 * InkPage.turnReach },
            suns: shining.isEmpty ? nil : shining)
    }
}
