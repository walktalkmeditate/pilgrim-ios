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
    }

    struct Moon: Equatable, Sendable {
        let index: Int
        let foot, top: Double
        /// The newest moon is still being walked, and lies under the sky of Path.
        let hasSky: Bool
        let dayOfYear, sunElevation: Double
        let isSouthern: Bool

        /// Where its name stands.
        var title: Double { hasSky ? top - 205 : top - 150 }
        var isMoonLeft: Bool { index.isMultiple(of: 2) == false }
        /// The trail keeps to the other side of the moon.
        var pass: InkPage.Pass { .init(up: top - 240, x: isMoonLeft ? 742 : 262) }
    }

    /// Where the words about a walk or a moon stand, as wide as they usually are.
    struct Words: Equatable, Sendable { let left, right, top, bottom: Double }

    private enum Room {
        /// Under the first walk of all there is the bar.
        static let first = 320.0, foot = 180.0, water = 245.0, dot = 200.0
        /// From the last walk up to the top of its moon.
        static let sky = 760.0, noSky = 300.0
        static let emptyMoon = 660.0
        /// As tall as a tall screen. Under a single walk there would otherwise be nothing.
        static let least = 2500.0
    }

    /// Both oldest first.
    private(set) var moons: [Moon] = []
    private(set) var places: [Place] = []
    private(set) var words: [Words] = []
    private var painted: [UUID: EmakiMonth.Walk] = [:]

    var height: Double { moons.last?.top ?? 0 }
    /// With a little land beyond the top, which shows behind the clock.
    var pageCount: Int { moons.isEmpty ? 0 : Int(((height + Self.headroom) / InkPage.height).rounded(.up)) }
    static let headroom = 600.0
    private var passes: [InkPage.Pass] { moons.filter(\.hasSky).map(\.pass) }

    /// `stretch` makes room for larger words: twice the text needs more land, not smaller walks.
    init(_ book: EmakiBook, stretch: Double = 1) {
        var up = max(0, Room.least - Self.height(of: book, stretch: stretch)), waters = 0, dots = 0
        for leaf in book.leaves {
            let foot = moons.isEmpty ? 0 : up, isNewest = leaf.moon == book.leaves.last?.moon, lunation = LunationCalendar.lunation(at: leaf.moon)
            up += moons.isEmpty ? Room.first : Room.foot
            for walk in book.walks[leaf.range] {
                let route = walk.isReleased ? nil : walk.line, room = (route == nil ? Room.dot : Room.water) * stretch
                // Water takes turns with water, or a run of dots would push it all to one side.
                let left = (route == nil ? dots : waters).isMultiple(of: 2)
                places.append(Place(
                    walk: walk, moon: leaf.moon, x: left ? 218 : 782, up: up + room - (route == nil ? Room.dot : Room.water) * 0.45, hasWater: route != nil,
                    width: 185 + 85 * EmakiMath.clamp(walk.km / 12)))
                if route != nil { painted[walk.id] = EmakiBook.painted(walk, at: 0, sun: 12) { _ in nil } }
                if route == nil { dots += 1 } else { waters += 1 }
                up += room
            }
            up += Self.head(of: leaf, isNewest: isNewest, stretch: stretch)
            moons.append(Moon(
                index: leaf.moon, foot: foot, top: up, hasSky: !isNewest,
                dayOfYear: EmakiAlmanac.dayOfYear(lunation, isSouthern: leaf.decided.isSouthern),
                sunElevation: leaf.decided.sun, isSouthern: leaf.decided.isSouthern))
        }
        words = places.map { Self.words(of: $0, trail: trail(at: $0.up), stretch: stretch) }
        words += moons.map { moon in
            let (left, right) = !moon.hasSky ? (72.0, 430.0) : (moon.isMoonLeft ? (278, 640) : (360, 720))
            return Words(left: left, right: right, top: moon.title, bottom: moon.title - 120 * (1 + (stretch - 1) * 1.6))
        }
    }

    private static func words(of place: Place, trail: Double, stretch: Double) -> Words {
        // Large words stand on two lines.
        let height = 46 + (stretch - 1) * 245
        if place.hasWater { return Words(left: place.x - 150, right: place.x + 150, top: place.up - 92, bottom: place.up - 92 - height) }
        let middle = place.x < 500 ? trail - 175 : trail + 175
        return Words(left: middle - 130, right: middle + 130, top: place.up + height / 2, bottom: place.up - height / 2)
    }

    /// From the last walk of a moon up to its top. A name in large words needs more of it.
    private static func head(of leaf: EmakiBook.Leaf, isNewest: Bool, stretch: Double) -> Double {
        if isNewest { return Room.noSky * (1 + (stretch - 1) * 2.5) }
        return (leaf.range.isEmpty ? Room.emptyMoon - Room.foot : Room.sky) + (stretch - 1) * 600
    }

    private static func height(of book: EmakiBook, stretch: Double) -> Double {
        book.leaves.reduce(Room.first - Room.foot) { height, leaf in
            let walks = book.walks[leaf.range].reduce(0.0) { $0 + ($1.isReleased || $1.line == nil ? Room.dot : Room.water) * stretch }
            return height + Room.foot + walks + head(of: leaf, isNewest: leaf.moon == book.leaves.last?.moon, stretch: stretch)
        }
    }

    static func == (a: Self, b: Self) -> Bool { a.moons == b.moons && a.places == b.places }

    /// How far across the page the trail is.
    func trail(at up: Double) -> Double { InkPage.trail(at: up, passes) }

    /// How far a moon still lights the land at night, from the top of its sky.
    private static let moonlight = (above: 460.0, below: 960.0)

    // MARK: - Pages

    func page(_ number: Int, on paper: InkPaper) -> InkPage {
        let bottom = Double(number) * InkPage.height, top = bottom + InkPage.height
        func shows(_ up: Double, above: Double, below: Double) -> Bool { up + above > bottom && up - below < top }
        // Higher up is farther away.
        let near = moons.reversed().filter { $0.top + 400 > bottom && $0.foot - 400 < top }
        let days = Dictionary(uniqueKeysWithValues: near.map { ($0.index, $0.dayOfYear) })
        let here = places.filter { shows($0.up, above: 200, below: 200) }
        return InkPage(
            number: number, paper: paper,
            skies: near.filter { $0.hasSky && shows($0.top, above: Self.moonlight.above, below: Self.moonlight.below) }.map {
                .init(moon: $0.index, top: $0.top, dayOfYear: $0.dayOfYear, sunElevation: $0.sunElevation, isMoonLeft: $0.isMoonLeft)
            },
            hills: near.flatMap { InkHills.of($0, words: words) }.filter { shows($0.base, above: $0.height * 1.5, below: $0.height * 0.6 + 40) },
            waters: here.compactMap { place in
                guard let walk = painted[place.walk.id], let day = days[place.moon] else { return nil }
                return .init(x: place.x, up: place.up, width: place.width, dayOfYear: day, walk: walk)
            },
            passes: passes.filter { shows($0.up, above: InkPage.passReach + 120, below: InkPage.passReach + 120) },
            trailFrom: max(0, bottom - 120), trailTo: min(height + 600, top + 120),
            dots: here.map(\.up).filter { shows($0, above: 20, below: 20) })
    }
}
