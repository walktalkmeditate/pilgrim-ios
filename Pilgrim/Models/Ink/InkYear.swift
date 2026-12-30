import CoreGraphics
import Foundation

/// A year as one tall picture: its moons above each other, each a range of hills in its season with its largest water, on one
/// trail from the first to the last. The land itself would be about fifty times as high as it is wide.
struct InkYear: Equatable, Sendable {
    struct Moon: Equatable, Sendable {
        let index: Int
        let dayOfYear: Double
        let rule: EmakiRule?
        /// Its largest. Nil when all routes are gone, or none was long enough.
        let water: EmakiMonth.Walk?
        let trace: InkTrace?
        let walks: Int
        let talkMinutes: Double
    }

    let year: Int
    /// Oldest first.
    let moons: [Moon]
    /// The light of the last one, in whose sky the picture ends.
    let sunElevation: Double
    let walkCount: Int
    let km: Double

    private static let foot = 200.0, band = 300.0, head = 640.0

    var height: Double { max(InkPage.height, Self.foot + Double(moons.count) * Self.band + Self.head) }
    var pageCount: Int { Int((height / InkPage.height).rounded(.up)) }
    /// A short year begins higher up, and the empty land is below it.
    private func bottom(of number: Int) -> Double { height - Self.head - Double(moons.count - number) * Self.band }
    /// Where the land of a moon begins.
    func foot(of number: Int) -> Double { bottom(of: number) }
    /// Where its trail goes over the last mountain.
    var passes: [InkPage.Pass] { (moons.last.map { [InkPage.Pass(up: height - 240, x: $0.index.isMultiple(of: 2) ? 262 : 742)] }) ?? [] }

    /// Pages as those of the land, from the bottom up.
    func pages(on paper: InkPaper) -> [InkPage] {
        guard let last = moons.last else { return [] }
        let isLeft = last.index.isMultiple(of: 2) == false
        let sky = InkPage.Sky(
            moon: last.index, top: height, dayOfYear: last.dayOfYear, sunElevation: last.rule == .eclipse ? -16 : sunElevation, isMoonLeft: isLeft,
            isEclipsed: last.rule == .eclipse)
        let top = InkLand.Moon(
            index: last.index, foot: height - Self.head, top: height, hasSky: true, dayOfYear: last.dayOfYear, sunElevation: sunElevation, isSouthern: false)
        let hills = InkHills.range(of: top) + moons.indices.reversed().flatMap(hills)
        return (0..<pageCount).map { number in
            var page = InkPage(
                number: number, paper: paper, skies: [sky], hills: hills, waters: moons.indices.compactMap(water), passes: passes,
                trailFrom: max(70, Double(number) * InkPage.height - 120), trailTo: min(height + 60, Double(number + 1) * InkPage.height + 120),
                dots: moons.indices.flatMap(dots))
            page.marks = moons.indices.reversed().compactMap(mark)
            page.birds = moons.indices.compactMap(birds)
            page.rares = moons.indices.compactMap { index in
                guard let rule = moons[index].rule, rule != .noWalks else { return nil }
                let foot = bottom(of: index)
                // The last one ends far above the picture, or its ink would fade toward the upper edge.
                return InkPage.Rare(rule: rule, foot: foot, top: index == moons.count - 1 ? height + 400 : foot + Self.band)
            }
            return page
        }
    }

    // MARK: - One moon

    private func isLeft(_ number: Int) -> Bool { moons[number].index.isMultiple(of: 2) }

    private func hills(_ number: Int) -> [InkPage.Hill] {
        let moon = moons[number], foot = bottom(of: number), isLeft = isLeft(number), r = EmakiRandom(moon.index * 53 + 7)
        let snow = moon.dayOfYear > 335 || moon.dayOfYear < 60 ? 0.7 : 0
        func hill(_ x: Double, _ up: Double, _ width: Double, _ height: Double, tone: Double, sharp: Double, _ seed: Double) -> InkPage.Hill {
            InkPage.Hill(
                x: isLeft ? x : 1000 - x, base: foot + up, width: width, height: height, seed: Double(moon.index % 97) * 11 + seed, tone: tone, sharp: sharp,
                mist: 1.1, snow: sharp > 1 ? snow : snow * 0.5, dayOfYear: moon.dayOfYear)
        }
        // From the farthest to the nearest.
        return [
            hill(560 + 90 * r(), 262, 330, 62 + 22 * r(), tone: 0.3, sharp: 0.5, 3.1),
            hill(935 - 60 * r(), 190, 380, 104 + 46 * r(), tone: 0.38, sharp: 0.6, 17.9),
            hill(64 + 90 * r(), 74, 370, 196 + 74 * r(), tone: 0.46, sharp: 1.35, 29.3),
            hill(330 + 60 * r(), 18, 300, 58 + 26 * r(), tone: 0.36, sharp: 0.45, 41.7)
        ]
    }

    private func water(_ number: Int) -> InkPage.Water? {
        let moon = moons[number]
        guard let walk = moon.water else { return nil }
        return InkPage.Water(
            x: isLeft(number) ? 768 : 232, up: bottom(of: number) + 108, width: 180 + 80 * EmakiMath.clamp(walk.km / 12), dayOfYear: moon.dayOfYear, walk: walk,
            isMirror: walk.sitMinutes >= 5)
    }

    private func mark(_ number: Int) -> InkPage.Mark? {
        let moon = moons[number]
        return moon.trace.map {
            InkPage.Mark(
                x: isLeft(number) ? 150 : 850, base: bottom(of: number) + 34, height: 118, trace: $0, dayOfYear: moon.dayOfYear, seed: moon.index * 31 + 5)
        }
    }

    private func birds(_ number: Int) -> InkPage.Birds? {
        let moon = moons[number]
        guard moon.talkMinutes > 30 else { return nil }
        return InkPage.Birds(x: isLeft(number) ? 700 : 300, up: bottom(of: number) + 262, minutes: min(24, moon.talkMinutes / 6), seed: moon.index)
    }

    /// One for each walk, evenly along the trail, and none on top of another.
    private func dots(_ number: Int) -> [Double] {
        let foot = bottom(of: number), count = min(moons[number].walks, 16)
        return (0..<count).map { foot + (Double($0) + 0.5) * Self.band / Double(count) }
    }
}

extension InkYear {
    /// Years are numbered alike whatever calendar the phone shows. In the Japanese one they begin anew with each emperor.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// The years somebody walked in, from the first to the last.
    static func years(in book: EmakiBook, calendar: Calendar = InkYear.calendar) -> [Int] {
        Set(book.walks.map { calendar.component(.year, from: $0.start) }).sorted()
    }

    init?(_ year: Int, in roll: EmakiRoll, colors: [String: [[Double]]], calendar: Calendar = InkYear.calendar) {
        let book = roll.book, traces = InkTraces.all(in: book, shared: roll.shared, colors: colors)
        var moons: [Moon] = [], suns: [Double] = [], walked: [EmakiWalk] = []
        for leaf in book.leaves {
            let walks = book.walks[leaf.range].filter { calendar.component(.year, from: $0.start) == year }
            // Between two walks a moon without any hangs here, too.
            if walks.isEmpty, moons.isEmpty { continue }
            let kept = walks.filter { !$0.isReleased && $0.line != nil }, longest = kept.max { $0.km < $1.km }
            let kinds = InkTrace.Kind.allCases
            let trace = walks.compactMap { traces[$0.id] }.min { kinds.firstIndex(of: $0.kind) ?? 0 < kinds.firstIndex(of: $1.kind) ?? 0 }
            moons.append(Moon(
                index: leaf.moon, dayOfYear: EmakiAlmanac.dayOfYear(LunationCalendar.lunation(at: leaf.moon), isSouthern: leaf.decided.isSouthern),
                rule: leaf.decided.rule, water: longest.map { EmakiBook.painted($0, at: 0, sun: 12) { _ in nil } }, trace: trace, walks: walks.count,
                talkMinutes: walks.reduce(0) { $0 + $1.talkMinutes }))
            suns.append(leaf.decided.sun)
            walked += walks
        }
        while moons.last?.walks == 0 {
            moons.removeLast()
            suns.removeLast()
        }
        guard !moons.isEmpty else { return nil }
        self.init(year: year, moons: moons, sunElevation: suns.last ?? 0, walkCount: walked.count, km: walked.reduce(0) { $0 + $1.km })
    }

    /// The pages there are so far, one on top of the other, on the paper of the rest.
    static func joined(_ pages: [CGImage], height: Double, paper: InkPaper = .light) -> CGImage? {
        let width = Int(EmakiCanvas.w), tall = Int(height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: width, height: tall, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let land = InkPainter.land(on: paper)
        context.setFillColor(CGColor(srgbRed: land.x, green: land.y, blue: land.z, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: tall))
        for (number, page) in pages.enumerated() {
            context.draw(page, in: CGRect(x: 0, y: Double(number) * InkPage.height, width: EmakiCanvas.w, height: InkPage.height))
        }
        return context.makeImage()
    }
}
