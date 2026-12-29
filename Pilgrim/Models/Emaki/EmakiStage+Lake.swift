import CoreGraphics
import Foundation

struct EmakiLake {
    let outline: [CGPoint]
    let x, y, width, tilt, scale: Double
    /// True well inside the shore, where a leaf or boat may float.
    let contains: (Double, Double) -> Bool
}

/// How far every pixel around a lake is from its shore, and whether it is water.
private final class EmakiShoreline {
    let columns, rows: Range<Int>
    let distance: EmakiField
    let isWater: [Bool]

    init(columns: Range<Int>, rows: Range<Int>, distance: EmakiField, isWater: [Bool]) {
        self.columns = columns
        self.rows = rows
        self.distance = distance
        self.isWater = isWater
    }

    func place(_ column: Int, _ row: Int) -> Int { (row - rows.lowerBound) * columns.count + column - columns.lowerBound }
}

extension EmakiStage {

    /// A loop closes on itself, so it holds water. Any other walk becomes a long, narrow lake along its own line.
    @discardableResult
    func paintLake(
        _ walk: EmakiMonth.Walk, x: Double, y: Double, width: Double, tilt: Double = 0.36, depth: Double = 0.5, tone: Double = 1
    ) -> EmakiLake {
        let scale = width / 420, halfWidth = walk.isLoop ? nil : width * 0.06
        let outline = halfWidth.map { Self.middleLine(of: walk.route, x: x, y: y, width: width - 2 * $0, tilt: tilt) }
            ?? Self.shore(of: walk.route, x: x, y: y, width: width, tilt: tilt)
        let frame = CGRect(x: x - width / 2, y: y - width * tilt / 2, width: width, height: width * tilt)
        let line = measureShore(outline, halfWidth: halfWidth, within: frame, scale: scale)
        let canvas = self.canvas, noise = EmakiNoise.shared, paper = canvas.paper, water = ground.water, bank = ground.land
        let start = canvas.top, margin = 30 * scale + 8
        // From the lake itself and not from the rows on this sheet, which may show only half of it.
        let first = canvas.isWindow ? frame.minY - margin : Double(line.rows.lowerBound)
        let tall = canvas.isWindow ? frame.height + 2 * margin : Double(line.rows.count)
        canvas.rows(line.rows) { row in
            let py = Double(row), nearness = (Double(row) - first) / tall
            for column in line.columns {
                let place = line.place(column, row), index = row * EmakiCanvas.width + column, px = Double(column)
                let signed = Double(line.distance.values[place]) * (line.isWater[place] ? -1 : 1)
                let edge = signed / scale + (noise.fractal(px * 0.03, (py + start) * 0.08, 3) - 0.5) * 9
                if edge > 22 { continue }
                let inside = 1 - EmakiMath.smoothstep(-1.2, 1.2, edge)
                if inside < 1 {
                    let broken = EmakiMath.smoothstep(0.3, 0.75, noise(px * 0.04 + 7, (py + start) * 0.12))
                    let stroke = 0.16 * exp(-edge / 7) + 0.42 * exp(-edge / 1.6) * broken
                    canvas.ink(index, (1 - inside) * tone * stroke, bank)
                }
                if inside > 0 {
                    let ripple = EmakiMath.smoothstep(0.58, 0.76, noise.fractal(px * 0.007, (py + start) * 0.15, 3))
                    let calm = ripple * EmakiMath.smoothstep(4, 16, -edge) * 0.2 * (0.5 + depth)
                    let body = 0.4 * exp(edge / 15) + EmakiMath.mix(0.12, 0.34, EmakiMath.clamp(nearness)) * depth * 1.6
                    canvas.lift(index, inside * 0.9, paper)
                    canvas.ink(index, inside * tone * (body + calm), water)
                }
            }
        }
        canvas.claimMiddles(EmakiCanvas.Box(x0: frame.minX, y0: frame.minY, x1: frame.maxX, y1: frame.maxY)) { px, py in
            let column = Int(px), row = Int(py)
            return line.columns.contains(column) && line.rows.contains(row) && line.isWater[line.place(column, row)]
        }
        if canvas.isWindow {
            // This sheet may show only half of it, and what floats on it must float on both halves alike.
            return EmakiLake(outline: outline, x: x, y: y, width: width, tilt: tilt, scale: scale) { px, py in
                Self.floats(CGPoint(px, py), on: outline, halfWidth: halfWidth, from: 9 * scale)
            }
        }
        return EmakiLake(outline: outline, x: x, y: y, width: width, tilt: tilt, scale: scale) { px, py in
            let column = Int(px), row = Int(py)
            guard px > Double(line.columns.lowerBound), px < Double(line.columns.upperBound),
                  py > Double(line.rows.lowerBound), py < Double(line.rows.upperBound) else { return false }
            let place = line.place(column, row)
            return line.isWater[place] && Double(line.distance.values[place]) > 9 * scale
        }
    }

    /// Whether a point is on the water and at least this far from its shore.
    private static func floats(_ point: CGPoint, on outline: [CGPoint], halfWidth: Double?, from shore: Double) -> Bool {
        var nearest = Double.infinity, isInside = false
        for index in outline.indices {
            let next = halfWidth == nil ? (index + 1) % outline.count : min(index + 1, outline.count - 1)
            let a = outline[index], b = outline[next], dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
            let t = length == 0 ? 0 : EmakiMath.clamp(((point.x - a.x) * dx + (point.y - a.y) * dy) / length)
            nearest = min(nearest, hypot(point.x - a.x - t * dx, point.y - a.y - t * dy))
            if (a.y > point.y) != (b.y > point.y), point.x < a.x + (point.y - a.y) / (b.y - a.y) * dx { isInside.toggle() }
        }
        if let halfWidth { return nearest < halfWidth - shore }
        return isInside && nearest > shore
    }

    static func shore(of route: [[Double]], x: Double, y: Double, width: Double, tilt: Double) -> [CGPoint] {
        let xs = route.map { $0[0] }, ys = route.map { $0[1] }
        let left = xs.min() ?? 0, top = ys.min() ?? 0
        // A route that only runs one way has no width to divide by.
        let across = (xs.max() ?? 0) - left, down = (ys.max() ?? 0) - top
        let spanX = across == 0 ? 1 : across, spanY = down == 0 ? 1 : down
        return route.map { point in
            CGPoint(x + ((point[0] - left) / spanX - 0.5) * width, y + ((point[1] - top) / spanY - 0.5) * width * tilt)
        }
    }

    /// Keeps the line's proportions, and lays its longer side across the page.
    static func middleLine(of route: [[Double]], x: Double, y: Double, width: Double, tilt: Double) -> [CGPoint] {
        let xs = route.map { $0[0] }, ys = route.map { $0[1] }
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return [] }
        let isTall = bottom - top > right - left, longest = max(right - left, bottom - top), span = longest == 0 ? 1 : longest
        return route.map { point in
            let across = (point[0] - (left + right) / 2) / span, down = (point[1] - (top + bottom) / 2) / span
            return CGPoint(x + (isTall ? down : across) * width, y + (isTall ? across : down) * width * tilt)
        }
    }

    /// With `halfWidth` the outline is the middle of the water; without, it is the shore and closes on itself.
    private func measureShore(_ outline: [CGPoint], halfWidth: Double?, within frame: CGRect, scale: Double) -> EmakiShoreline {
        let margin = 30 * scale + 8, reach = 70 * scale + 10 + (halfWidth ?? 0)
        let left = max(0, Int(frame.minX - margin)), top = max(0, Int(frame.minY - margin))
        let columns = left..<max(left, min(EmakiCanvas.width, Int(frame.maxX + margin)))
        let rows = top..<max(top, min(EmakiCanvas.height, Int(frame.maxY + margin)))
        let distance = EmakiField(count: columns.count * rows.count, filledWith: 1000)
        for index in outline.indices {
            let next = halfWidth == nil ? (index + 1) % outline.count : min(index + 1, outline.count - 1)
            let a = outline[index], b = outline[next]
            let dx = b.x - a.x, dy = (b.y - a.y) * 2.3, squared = dx * dx + dy * dy, length = squared == 0 ? 1 : squared
            let x0 = Double(left), y0 = Double(top)
            let near = EmakiMath.span(min(a.x, b.x) - reach - x0, max(a.x, b.x) + reach - x0, limit: columns.count)
            let level = EmakiMath.span(min(a.y, b.y) - reach / 2.3 - y0, max(a.y, b.y) + reach / 2.3 - y0, limit: rows.count)
            for row in level {
                for column in near {
                    let px = Double(column) + x0 - a.x, py = (Double(row) + y0 - a.y) * 2.3
                    let u = EmakiMath.clamp((px * dx + py * dy) / length), ox = px - u * dx, oy = py - u * dy
                    let place = row * columns.count + column, away = (ox * ox + oy * oy).squareRoot()
                    if away < Double(distance.values[place]) { distance.values[place] = Float(away) }
                }
            }
        }
        if let halfWidth {
            let isWater = (0..<columns.count * rows.count).map { place -> Bool in
                let beyond = Double(distance.values[place]) - halfWidth
                distance.values[place] = Float(abs(beyond))
                return beyond < 0
            }
            return EmakiShoreline(columns: columns, rows: rows, distance: distance, isWater: isWater)
        }
        brush.setAlpha(1)
        brush.addLines(between: outline)
        brush.closePath()
        brush.fillPath()
        return EmakiShoreline(columns: columns, rows: rows, distance: distance, isWater: canvas.readScratch(columns, rows))
    }

    /// A low island with pines.
    func paintIslet(x: Double, y: Double, scale s: Double, _ r: EmakiRandom, pines: Int = 2, lean: Double = 0) {
        let width = 74 * s
        canvas.paintRidge(EmakiRidge(
            x: x, width: width, height: 15 * s, base: y + 6 * s, seed: x * 0.01 + y * 0.007, tone: 0.85,
            pigment: ground.land, foot: ground.foot, rough: 2, sharp: 0.1, mist: 0.8))
        for index in 0..<pines {
            let px = x + (Double(index) - Double(pines - 1) / 2) * 34 * s + (r() - 0.5) * 12 * s
            let height = (100 + r() * 70) * s * (index == pines >> 1 ? 1.15 : 0.8), tilt = (r() - 0.5) * 0.5 + lean
            canvas.sketchPine(x: px, y: y - 5 * s, height: height, r, lean: tilt)
        }
        let box = EmakiCanvas.Box(x0: x - width * 2, y0: y - 240 * s, x1: x + width * 2, y1: y + 20 * s)
        canvas.press(ground.land, 1.25, box, grain: 0.35)
    }

    /// Paints with mist and gaps lifting toward another color, as over water or at night.
    func veiled(_ paper: EmakiPigment, _ paint: () -> Void) {
        let before = canvas.paper
        canvas.paper = paper
        paint()
        canvas.paper = before
    }

    /// The walk whose water has been visited often enough to grow.
    var returningWalk: EmakiMonth.Walk? {
        guard month.hasReturningLake, let home = month.returningWalk else { return nil }
        return month.walks.first { $0.index == home }
    }

    /// Time spent sitting stills the water under the hills until it holds them.
    func paintMirror(below top: Double, stillness: Double, pigment: EmakiPigment) {
        let depth = EmakiCanvas.h * EmakiMath.mix(0.05, 0.15, stillness), width = EmakiCanvas.width
        let kept = (Int(top + 2) * width) * 3, source = EmakiField(copying: canvas.pixels, count: kept)
        let canvas = self.canvas, noise = EmakiNoise.shared, paper = canvas.paper, first = Int(top)
        let steps = Int(depth.rounded(.up)), last = min(EmakiCanvas.height, first + steps)
        canvas.rows(first..<max(first, last)) { row in
            let step = Double(row - first), q = step / depth, y = Double(row)
            let fade = (0.34 + 0.38 * stillness) * pow(1 - q, 1.2) * EmakiMath.smoothstep(0, 0.06, q + 0.02)
            for column in 0..<width {
                let x = Double(column), ripple = (noise.fractal(x * 0.012, y * 0.3, 2) - 0.5) * (4 + 34 * q)
                let wave = (noise(x * 0.02, y * 0.8) - 0.5) * 9
                let fromRow = min(max(Int(top - 3 - step * 1.55 + wave), 0), Int(top - 1))
                let fromColumn = min(max(Int(x + ripple), 0), width - 1)
                let from = (fromRow * width + fromColumn) * 3, index = row * width + column
                for channel in 0..<3 {
                    let here = Double(canvas.pixels[index * 3 + channel]), sheet = paper[channel]
                    let held = Double(source.values[from + channel]) * 0.5 + sheet * 0.5 * (here / sheet)
                    canvas.pixels[index * 3 + channel] = Float(EmakiMath.mix(here, held, fade))
                }
                let streak = EmakiMath.smoothstep(0.62, 0.78, noise.fractal(x * 0.006, y * 0.26, 3)) * 0.13 * stillness * (1 - q)
                canvas.ink(index, 0.1 * fade + streak, pigment)
            }
        }
    }

    /// Released walks have no route or weather left. Each one raises the far mountains a little.
    func paintReleasedRange(base height: Double) {
        let walks = month.released, count = Double(walks.count), r = chance(23)
        let focus = moon.x < 0.5 ? EmakiMath.mix(0.6, 0.74, r()) : EmakiMath.mix(0.26, 0.4, r())
        let share = EmakiMath.mix(1, height / 0.475, 0.5), longest = walks.map(\.km).max() ?? 1
        let peak = EmakiCanvas.h * EmakiMath.clamp(0.05 + count * 0.0062, 0, 0.235) * share, base = EmakiCanvas.h * height
        var lights: [(x: Double, y: Double, radius: Double)] = []
        for (index, walk) in walks.enumerated() {
            let q = (Double(index) + 0.5) / count
            let u = (Double(index) * 0.618034 + r() * 0.06 + 0.17).truncatingRemainder(dividingBy: 1)
            let x = EmakiMath.mix(-0.04, 1.04, u)
            let main = exp(-pow((x - focus) / 0.27, 2)), other = 0.46 * exp(-pow((x - (1 - focus)) / 0.24, 2))
            let size = 0.55 + 0.45 * (longest > 0 ? walk.km / longest : 1)
            let rise = (0.22 + 0.78 * max(main, other)) * EmakiMath.mix(1, 0.36, q)
            let h = peak * rise * size * (0.82 + r() * 0.3), foot = base + EmakiCanvas.h * 0.05 * (q - 0.5)
            owned(by: [.released(index)]) {
                canvas.paintRidge(EmakiRidge(
                    x: x * EmakiCanvas.w, width: EmakiCanvas.w * (0.15 + 0.17 * size) * EmakiMath.mix(1.15, 0.85, q), height: h,
                    base: foot, seed: Double(index) * 5.31 + Double(month.id), tone: EmakiMath.mix(0.3, 0.66, pow(q, 1.3)),
                    pigment: ground.land, foot: ground.foot, sharp: EmakiMath.mix(1.5, 0.6, q), mist: EmakiMath.mix(1.25, 1, q)))
            }
            let drift = (r() - 0.5) * 90
            if walk.sunElevation < -6 {
                lights.append((x * EmakiCanvas.w + drift, foot - h * 0.1, 6 + 6 * q))
            }
        }
        for light in lights {
            paintLantern(x: EmakiMath.clamp(light.x, 14, EmakiCanvas.w - 14), y: light.y, radius: light.radius)
        }
    }
}
