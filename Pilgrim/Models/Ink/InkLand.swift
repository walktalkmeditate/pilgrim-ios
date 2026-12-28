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

    private enum Room {
        static let foot = 180.0, water = 245.0, dot = 200.0
        /// From the last walk up to the top of its moon.
        static let sky = 760.0, noSky = 210.0
        static let emptyMoon = 660.0
    }

    /// Both oldest first.
    private(set) var moons: [Moon] = []
    private(set) var places: [Place] = []
    private var painted: [UUID: EmakiMonth.Walk] = [:]

    var height: Double { moons.last?.top ?? 0 }
    var pageCount: Int { Int((height / InkPage.height).rounded(.up)) }
    private var passes: [InkPage.Pass] { moons.filter(\.hasSky).map(\.pass) }

    /// `stretch` makes room for larger words: twice the text needs more land, not smaller walks.
    init(_ book: EmakiBook, stretch: Double = 1) {
        var up = 0.0, waters = 0, dots = 0
        for leaf in book.leaves {
            let foot = up, isNewest = leaf.moon == book.leaves.last?.moon, lunation = LunationCalendar.lunation(at: leaf.moon)
            up += Room.foot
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
            up += leaf.range.isEmpty && !isNewest ? Room.emptyMoon - Room.foot : (isNewest ? Room.noSky * (1 + (stretch - 1) * 2.5) : Room.sky)
            moons.append(Moon(
                index: leaf.moon, foot: foot, top: up, hasSky: !isNewest,
                dayOfYear: EmakiAlmanac.dayOfYear(lunation, isSouthern: leaf.decided.isSouthern),
                sunElevation: leaf.decided.sun, isSouthern: leaf.decided.isSouthern))
        }
    }

    static func == (a: Self, b: Self) -> Bool { a.moons == b.moons && a.places == b.places }

    /// How far across the page the trail is.
    func trail(at up: Double) -> Double { InkPage.trail(at: up, passes) }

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
            skies: near.filter { $0.hasSky && shows($0.top, above: 0, below: 760) }.map {
                .init(moon: $0.index, top: $0.top, dayOfYear: $0.dayOfYear, sunElevation: $0.sunElevation, isMoonLeft: $0.isMoonLeft)
            },
            hills: near.flatMap { InkHills.of($0) }.filter { shows($0.base, above: $0.height * 1.5, below: $0.height * 0.6 + 40) },
            waters: here.compactMap { place in
                guard let walk = painted[place.walk.id], let day = days[place.moon] else { return nil }
                return .init(x: place.x, up: place.up, width: place.width, dayOfYear: day, walk: walk)
            },
            passes: passes.filter { shows($0.up, above: InkPage.passReach + 120, below: InkPage.passReach + 120) },
            trailFrom: max(0, bottom - 120), trailTo: min(height + 600, top + 120),
            dots: here.map(\.up).filter { shows($0, above: 20, below: 20) })
    }
}
