import CoreGraphics
import Foundation

/// What the month earned, to be set down wherever a scene has room for it.
struct EmakiMarks {
    let hasRedTree, hasBlossom, hasGate, hasGold, hasGrove, hasRain, isOvercast: Bool
    let talkMinutes: Double
    let photos: [(walk: EmakiMonth.Walk, colors: [[Double]])]
    let waypoints: Int
    let nightWalks: [EmakiMonth.Walk]

    init(_ walks: [EmakiMonth.Walk]) {
        hasRedTree = walks.contains { $0.mark == .transformative }
        hasGold = walks.contains { $0.mark == .extraordinary }
        hasGrove = walks.contains { $0.mark == .peaceful }
        hasBlossom = walks.contains { $0.seekArrivals > 0 }
        hasGate = walks.contains(where: \.honorArrival)
        hasRain = walks.contains { $0.condition == .rain }
        isOvercast = walks.contains { $0.condition == .overcast }
        talkMinutes = walks.map(\.talkMinutes).max() ?? 0
        photos = walks.flatMap { walk in walk.photos.filter { !$0.isEmpty }.map { (walk, $0) } }
        waypoints = walks.map(\.waypoints).reduce(0, +)
        nightWalks = walks.filter { $0.sunElevation < -6 }
    }
}

/// The places a scene offers, in fractions of the page.
struct EmakiSpots {
    struct Place {
        let x, y, size, tone: Double

        init(_ x: Double, _ y: Double, _ size: Double, tone: Double = 0.8) {
            self.x = x
            self.y = y
            self.size = size
            self.tone = tone
        }
    }

    var gate, grove, red, bloom, stones, flowers, birds: Place?
    var gold: (y: Double, side: Double)?
}

extension EmakiStage {

    /// A scene calls this at the moment in its painting when these belong.
    func place(_ spots: EmakiSpots) {
        let width = EmakiCanvas.w, height = EmakiCanvas.h
        if let spot = spots.gate, marks.hasGate {
            owned(by: month.walks.first(where: \.honorArrival)) {
                paintGate(x: spot.x * width, y: spot.y * height, height: spot.size, tone: spot.tone)
            }
        }
        if let spot = spots.grove, marks.hasGrove {
            owned(by: walk(marked: .peaceful)) { paintGrove(x: spot.x * width, y: spot.y * height, scale: spot.size) }
        }
        if let spot = spots.red, marks.hasRedTree {
            owned(by: walk(marked: .transformative)) {
                paintBlossom(x: spot.x * width, y: spot.y * height, height: spot.size * height, chance(3), pigment: .leafRed)
            }
        }
        if let spot = spots.bloom, marks.hasBlossom {
            owned(by: month.walks.first { $0.seekArrivals > 0 }) {
                paintBlossom(x: spot.x * width, y: spot.y * height, height: spot.size * height, chance(4), pigment: .blossomPink)
            }
        }
        if let spot = spots.stones, marks.waypoints > 0 {
            shared(by: month.walks.filter { $0.waypoints > 0 }) {
                paintStones(marks.waypoints, x: spot.x * width, y: spot.y * height, scale: spot.size)
            }
        }
        if let spot = spots.flowers, !marks.photos.isEmpty { paintBeds(x: spot.x * width, y: spot.y * height, scale: spot.size) }
        if let spot = spots.birds, marks.talkMinutes > 2 {
            let isFlock = marks.talkMinutes > 30, paint = isFlock ? paintMurmur : paintBirds
            owned(by: month.walks.first { $0.talkMinutes == marks.talkMinutes }) {
                paint(marks.talkMinutes, spot.x * width, spot.y * height, spot.size, chance(13))
            }
        }
        if let gold = spots.gold, marks.hasGold {
            owned(by: walk(marked: .extraordinary)) { paintGold(at: gold.y * height, side: gold.side) }
        }
    }

    private func walk(marked mark: EmakiMark) -> EmakiMonth.Walk? { month.walks.first { $0.mark == mark } }

    /// Up to four photos, side by side.
    private func paintBeds(x: Double, y: Double, scale: Double) {
        let r = chance(17), shown = min(4, marks.photos.count), share = Double(shown)
        for index in 0..<shown {
            let step = ((Double(index) + 0.5) / share * 160).rounded(.down)
            let along = (step / 160 - 0.5) * 150 * scale * share / 2
            let photo = marks.photos[index]
            owned(by: photo.walk) { paintFlowers(photo.colors, at: CGPoint(x + along, y), scale: scale, share: share, r) }
        }
    }

    private func paintGrove(x: Double, y: Double, scale s: Double) {
        let r = chance(11)
        for index in 0..<5 {
            let offset = Double(index - 2), height = (105 - abs(offset) * 18 + r() * 20) * s, tilt = (r() - 0.5) * 0.3 + lean
            canvas.sketchPine(x: x + offset * 30 * s, y: y + Double(index % 2) * 5 * s, height: height, r, lean: tilt)
        }
        let box = EmakiCanvas.Box(x0: x - 160 * s, y0: y - 180 * s, x1: x + 160 * s, y1: y + 14 * s)
        canvas.press(ground.land, 1.2, box, grain: 0.35)
    }

    /// Far hills: at least `count`, so the page has a horizon; more and taller for each released walk.
    func paintFarHills(atLeast count: Int, _ ridge: (_ index: Int, _ count: Int, _ rise: Double) -> EmakiRidge) {
        let released = month.released.count, shown = max(count, min(9, released)), rise = 1 + min(0.9, Double(released) * 0.06)
        apart(23) {
            for index in 0..<shown {
                owned(by: released == 0 ? [] : [.released(index % released)]) { canvas.paintRidge(ridge(index, shown, rise)) }
            }
        }
    }

    /// Weather that is not the scene's own subject stays in the distance.
    func paintAir(horizon: Double, marks: EmakiMarks? = nil) {
        let marks = marks ?? self.marks, r = chance(19), width = EmakiCanvas.w, height = EmakiCanvas.h
        if marks.isOvercast {
            paintHaze(seed: 2, y: horizon * height, r)
            paintHaze(seed: 5, y: horizon * height - 30, r)
        }
        if marks.hasRain {
            let side = isLeft ? 0.74 : 0.26
            for _ in 0..<190 {
                let x = side * width + (r() + r() - 1) * width * 0.22
                let y = height * (horizon - 0.2) + r() * height * 0.14, length = 40 + r() * 70
                brush.setAlpha(0.12 + r() * 0.25)
                brush.setLineWidth(0.5 + r() * 0.7)
                brush.setLineCap(.round)
                brush.move(to: CGPoint(x, y))
                brush.addLine(to: CGPoint(x - length * 0.2, y + length))
                brush.strokePath()
            }
            canvas.press(.slate, 0.8)
        }
        for (index, walk) in marks.nightWalks.prefix(6).enumerated() {
            let x = (Double(index) * 0.618 + 0.23).truncatingRemainder(dividingBy: 1)
            let y = (horizon + 0.008 + r() * 0.012) * height
            owned(by: walk) { paintLantern(x: EmakiMath.mix(0.06, 0.94, x) * width, y: y, radius: 7 + r() * 3) }
        }
    }
}
