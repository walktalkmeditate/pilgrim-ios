import CoreGraphics
import Foundation

/// What a place walked again and again has grown, at the counts cairns already use.
enum EmakiLakeStage: Int, CaseIterable, Comparable {
    case pale = 1, deeper = 3, lotus = 7, flowering = 12, heron = 42, boat = 77, moonlit = 108

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    init(visits: Int) { self = Self.allCases.last { visits >= $0.rawValue } ?? .pale }

    fileprivate var depth: Double {
        switch self {
        case .pale: 0.12
        case .deeper: 0.75
        case .lotus: 0.8
        case .flowering: 0.85
        case .heron: 0.92
        case .boat: 1
        case .moonlit: 1.05
        }
    }

    fileprivate var tone: Double {
        switch self {
        case .pale: 0.62
        case .deeper, .lotus, .flowering: 1
        case .heron: 1.05
        case .boat: 1.08
        case .moonlit: 1.1
        }
    }

    fileprivate var leaves: Int {
        switch self {
        case .pale, .deeper: 0
        case .lotus: 16
        case .flowering: 26
        case .heron: 34
        case .boat: 38
        case .moonlit: 40
        }
    }
}

private struct LotusLeaf { let x, y, radius, turn: Double }

extension EmakiStage {

    @discardableResult
    func paintReturningLake(
        _ walk: EmakiMonth.Walk, x: Double, y: Double, width: Double, tilt: Double = 0.42, visits: Int? = nil, tone: Double = 1
    ) -> EmakiLake {
        let stage = EmakiLakeStage(visits: visits ?? month.visits), s = width / 760
        // Seeded by the place and not the moon, so its leaves stay where they were.
        let landmark = walk.route.indices.contains(40) ? walk.route[40][0] : walk.route.last?[0] ?? 0
        let r = EmakiRandom(Int(((landmark + 9) * 1000 + 0.5).rounded(.down)) + 77)
        let lake = paintLake(walk, x: x, y: y, width: width, tilt: tilt, depth: stage.depth, tone: stage.tone * tone)
        let box = EmakiCanvas.Box(x0: x - width * 0.6, y0: y - width * 0.5, x1: x + width * 0.6, y1: y + width * 0.4)
        if stage >= .moonlit { paintMoon(in: lake, scale: s) }
        if stage >= .lotus {
            let leaves = scatterLeaves(on: lake, count: stage.leaves, scale: s, r)
            paintLeaves(leaves, scale: s, box: box)
            if stage >= .flowering {
                let flowers = leaves.enumerated().filter { $0.offset % 3 == 1 }.map(\.element).prefix(stage >= .heron ? 9 : 7)
                for leaf in flowers { paintLotus(beside: leaf, scale: s, box: box, r) }
            }
        }
        let boat = CGPoint(x - width * 0.2, y + width * 0.015)
        if stage >= .boat, lake.contains(boat.x, boat.y) { paintBoat(x: boat.x, y: boat.y, length: 82 * s, scale: s) }
        if stage >= .heron, !lake.outline.isEmpty {
            let hx = x + width * 0.335, hy = y - width * 0.015
            paintAnimal(.heron, x: hx, y: hy, height: 205 * s, facing: -1)
            for index in 0..<4 {
                brush.setAlpha(0.4)
                let level = hy + Double(index) * 6 * s
                taper([CGPoint(hx - 24 * s, level), CGPoint(hx + 22 * s, level)], from: 1.6 * s, to: 0.8)
            }
            canvas.press(.sumi, 0.6, box)
        }
        return lake
    }

    /// The moon lies in it, whatever the hour.
    func paintMoon(in lake: EmakiLake, scale s: Double) {
        let radius = 58 * s, mx = lake.x + lake.width * 0.1, my = lake.y + lake.width * 0.02
        let canvas = self.canvas, noise = EmakiNoise.shared, top = canvas.top
        let columns = EmakiMath.span(mx - radius * 1.5, mx + radius * 1.5, limit: EmakiCanvas.width)
        canvas.rows(EmakiMath.span(my - radius, my + radius * 3, limit: EmakiCanvas.height)) { row in
            let y = Double(row), v = (y - my) / radius
            for column in columns where lake.contains(Double(column), y) {
                let x = Double(column), dx = x - mx + (noise(x * 0.02, (y + top) * 0.35) - 0.5) * 14 * s, dy = (y - my) / 0.62
                let disc = 1 - EmakiMath.smoothstep(radius - 2, radius + 2, (dx * dx + dy * dy).squareRoot())
                var trail = 0.0
                if v > 0.5 {
                    let broken = EmakiMath.smoothstep(0.52, 0.66, noise(3, (y + top) * 0.22 / s))
                    let ragged = abs(x - mx) / radius + (noise(x * 0.05, (y + top) * 0.3) - 0.5) * 0.5
                    let narrow = 1 - EmakiMath.smoothstep(0.3, 0.9, ragged)
                    trail = broken * narrow * (1 - EmakiMath.smoothstep(0.8, 2.6, v)) * 0.75
                }
                canvas.lift(row * EmakiCanvas.width + column, max(disc * 0.96, trail), EmakiPigment(0.985, 0.965, 0.9))
            }
        }
    }

    private func scatterLeaves(on lake: EmakiLake, count: Int, scale s: Double, _ r: EmakiRandom) -> [LotusLeaf] {
        var leaves: [LotusLeaf] = []
        for _ in 0..<900 where leaves.count < count {
            let a = r() * 6.28, q = 0.52 + 0.42 * r()
            let x = lake.x + cos(a) * q * lake.width * 0.47, y = lake.y + sin(a) * q * lake.width * lake.tilt * 0.47
            let near = EmakiMath.mix(0.75, 1.2, (y - lake.y) / (lake.width * lake.tilt) + 0.5)
            let radius = (15 + 17 * r()) * s * near
            guard lake.contains(x - radius, y), lake.contains(x + radius, y), lake.contains(x, y + radius * 0.4) else { continue }
            func distance(_ dx: Double, _ dy: Double) -> Double { (dx * dx + dy * dy).squareRoot() }
            if leaves.contains(where: { distance($0.x - x, ($0.y - y) * 2.2) < ($0.radius + radius) * 0.86 }) { continue }
            // The middle stays open for the boat and the moon.
            if distance(x - lake.x - lake.width * 0.1, (y - lake.y) * 1.6) < 92 * s { continue }
            leaves.append(LotusLeaf(x: x, y: y, radius: radius, turn: r() * 6.28))
        }
        return leaves.enumerated().sorted { ($0.element.y, $0.offset) < ($1.element.y, $1.offset) }.map(\.element)
    }

    private func paintLeaves(_ leaves: [LotusLeaf], scale s: Double, box: EmakiCanvas.Box) {
        func fill(_ leaf: LotusLeaf) {
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addArc(center: .zero, radius: 1, startAngle: leaf.turn + 0.22, endAngle: leaf.turn + 6.283 - 0.22, clockwise: false)
            path.closeSubpath()
            var place = CGAffineTransform(translationX: leaf.x, y: leaf.y).scaledBy(x: leaf.radius, y: leaf.radius * 0.42)
            if let flat = path.copy(using: &place) { brush.addPath(flat) }
            brush.fillPath()
        }
        brush.setAlpha(1)
        leaves.forEach(fill)
        canvas.wipe(canvas.paper, 0.8, box)
        for leaf in leaves {
            brush.setAlpha(0.55 + 0.4 * EmakiNoise.shared(leaf.x, leaf.y + canvas.top))
            fill(leaf)
        }
        canvas.press(.moss.blended(.matsu, 0.5), 1, box, grain: 0.4)
        for leaf in leaves {
            for vein in 0..<9 {
                let a = leaf.turn + 0.5 + Double(vein) * 0.66
                brush.setAlpha(0.6)
                let tip = CGPoint(leaf.x + cos(a) * leaf.radius * 0.86, leaf.y + sin(a) * leaf.radius * 0.36)
                taper([CGPoint(leaf.x, leaf.y), tip], from: 0.9 * s, to: 0.4)
            }
        }
        canvas.press(.matsu.blended(.sumi, 0.4), 0.9, box)
    }

    private func paintLotus(beside leaf: LotusLeaf, scale s: Double, box: EmakiCanvas.Box, _ r: EmakiRandom) {
        let x = leaf.x + leaf.radius * 0.3, h = (20 + r() * 16) * s, y = leaf.y, radius = 14 * s * EmakiMath.mix(0.8, 1.2, r())
        brush.setAlpha(0.8)
        taper(curve(CGPoint(x, y), CGPoint(x + 2, y - h * 0.5), CGPoint(x, y - h)), from: 2 * s, to: 1.4 * s)
        canvas.press(.moss.blended(.sumi, 0.3), 1.2, box)
        func petals(_ size: Double) {
            for turn in [-1.15, 1.15, -0.62, 0.62, 0] {
                brush.saveGState()
                brush.translateBy(x: x, y: y - h)
                brush.rotate(by: turn)
                brush.move(to: CGPoint(0, radius * 0.25))
                brush.addQuadCurve(to: CGPoint(0, -radius * 1.45 * size), control: CGPoint(-radius * 0.62 * size, -radius * 0.5))
                brush.addQuadCurve(to: CGPoint(0, radius * 0.25), control: CGPoint(radius * 0.62 * size, -radius * 0.5))
                brush.fillPath()
                brush.restoreGState()
            }
        }
        brush.setAlpha(1)
        petals(1)
        canvas.wipe(EmakiPigment(0.985, 0.955, 0.93), 0.97, box)
        brush.setAlpha(0.3)
        petals(1)
        canvas.press(.rose, 0.85, box, grain: 0.3)
        brush.setAlpha(0.45)
        petals(0.55)
        canvas.press(.rose, 0.7, box, grain: 0.3)
    }

    private func paintBoat(x: Double, y: Double, length l: Double, scale s: Double) {
        let box = EmakiCanvas.Box(x0: x - l * 1.6, y0: y - l * 1.4, x1: x + l * 1.6, y1: y + l * 0.8)
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x - l, y - l * 0.16))
        hull.addQuadCurve(to: CGPoint(x, y + l * 0.19), control: CGPoint(x - l * 0.55, y + l * 0.2))
        hull.addQuadCurve(to: CGPoint(x + l * 1.05, y - l * 0.22), control: CGPoint(x + l * 0.6, y + l * 0.19))
        hull.addQuadCurve(to: CGPoint(x - l, y - l * 0.16), control: CGPoint(x + l * 0.3, y + l * 0.02))
        hull.closeSubpath()
        brush.setAlpha(1)
        brush.addPath(hull)
        brush.fillPath()
        canvas.wipe(canvas.paper, 0.95, box)
        brush.addPath(hull)
        brush.fillPath()
        canvas.pool(.rust.blended(.sumi, 0.55), 1.3, box)
        brush.setLineWidth(2 * s)
        brush.addPath(hull)
        brush.strokePath()
        taper([CGPoint(x + l * 0.55, y + l * 0.22), CGPoint(x + l * 0.1, y - l * 0.95)], from: 2.4 * s, to: 1.8 * s)
        canvas.press(.sumi, 1.5, box)
        for index in 0..<5 {
            let step = Double(index), level = y + l * (0.27 + step * 0.07)
            brush.setAlpha(0.4)
            taper([CGPoint(x - l * (0.8 - step * 0.1), level), CGPoint(x + l * (0.8 - step * 0.12), level)], from: 2 * s, to: 1)
        }
        canvas.press(.sumi, 0.6, box)
    }
}
