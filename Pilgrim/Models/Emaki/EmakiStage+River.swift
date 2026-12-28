import CoreGraphics
import Foundation

/// One step along a stream: its place and half its width there.
struct EmakiRiverPoint { var x, y, halfWidth: Double }

struct EmakiRiverShape {
    var startX = 0.5, endX = 0.5, sway = 0.3, power = 1.9, farWidth = 3.0, nearWidth = 110.0
}

extension EmakiStage {
    /// The walk's own line, turned so it comes toward you.
    func riverPoints(_ walk: EmakiMonth.Walk, far: Double, near: Double, _ shape: EmakiRiverShape) -> [EmakiRiverPoint] {
        let route = outward(walk.route), line = straightened(route)
        let shown = Double(max(1, route.count - 1)) / Double(max(1, walk.route.count - 1))
        let widest = line.map { abs($0.y) }.max() ?? 0, reach = widest == 0 ? 1 : widest
        return line.enumerated().map { index, step in
            let along = EmakiMath.clamp(EmakiMath.mix(EmakiMath.clamp(step.x), Double(index) / 160, 0.72))
            let z = pow(along, shape.power)
            let middle = shape.startX * EmakiCanvas.w * (1 - z) + shape.endX * EmakiCanvas.w * z
            let bend = step.y / reach * EmakiCanvas.w * shape.sway * 0.9 * pow(along, 0.8)
            // The last steps run off the page, so the stream never ends in view.
            let runoff = index > 150 ? Double(index - 150) * 7 : 0
            // One long rest makes a pool, not a flood.
            let moment = Int((Double(index) * shown).rounded())
            let lingered = walk.dwell.indices.contains(moment) ? EmakiMath.clamp(walk.dwell[moment], 0.5, 2) : 1
            let width = EmakiMath.mix(shape.farWidth, shape.nearWidth, pow(along, 1.7)) * (0.75 + 0.5 * lingered * 0.6)
            return EmakiRiverPoint(x: middle + bend, y: EmakiMath.mix(far, near, z) + runoff, halfWidth: width)
        }
    }

    /// A walk that ends near where it began has no line from start to end to bend around, so only the way out is painted.
    private func outward(_ route: [[Double]]) -> [[Double]] {
        guard let first = route.first, let last = route.last else { return route }
        let away = route.map { hypot($0[0] - first[0], $0[1] - first[1]) }
        guard let far = away.indices.max(by: { away[$0] < away[$1] }), far > 0,
              hypot(last[0] - first[0], last[1] - first[1]) < away[far] * 0.35 else { return route }
        return Array(route[...far])
    }

    /// The route as 161 smoothed steps: x along the line from start to end, y away from it.
    private func straightened(_ route: [[Double]]) -> [CGPoint] {
        guard let first = route.first, let last = route.last else { return [] }
        let dx = last[0] - first[0], dy = last[1] - first[1]
        let measured = (dx * dx + dy * dy).squareRoot(), length = measured == 0 ? 1 : measured
        let ex = dx / length, ey = dy / length
        var line = (0...160).map { index -> CGPoint in
            let place = Int((Double(index) / 160 * Double(route.count - 1) + 0.5).rounded(.down))
            let x = route[place][0] - first[0], y = route[place][1] - first[1]
            return CGPoint((x * ex + y * ey) / length, (y * ex - x * ey) / length)
        }
        for _ in 0..<18 {
            let before = line
            for index in 1..<160 {
                let a = before[index - 1], b = before[index], c = before[index + 1]
                line[index] = CGPoint((a.x + 2 * b.x + c.x) / 4, (a.y + 2 * b.y + c.y) / 4)
            }
        }
        return line
    }

    /// Water along any line on the page.
    func paintFlow(_ points: [EmakiRiverPoint], tone: Double = 1) {
        guard let top = points.map(\.y).min(), let bottom = points.map(\.y).max() else { return }
        let y0 = max(0, Int(top - 20)), y1 = min(EmakiCanvas.height, Int(bottom + 40))
        guard y1 > y0 else { return }
        let width = EmakiCanvas.width, count = width * (y1 - y0)
        let shore = EmakiField(count: count, filledWith: 1000), scale = EmakiField(count: count, filledWith: 1)
        for index in points.indices.dropLast() {
            measure(from: points[index], to: points[index + 1], rows: y0..<y1, shore: shore, scale: scale)
        }
        let canvas = self.canvas, noise = EmakiNoise.shared, paper = canvas.paper, water = ground.water, bank = ground.land, start = canvas.top
        canvas.rows(y0..<y1) { row in
            let y = Double(row)
            for column in 0..<width {
                let place = (row - y0) * width + column, index = row * width + column, x = Double(column)
                let distance = Double(shore.values[place]) / Double(scale.values[place])
                let edge = distance + (noise.fractal(x * 0.03, (y + start) * 0.08, 3) - 0.5) * 9
                if edge > 24 { continue }
                let inside = 1 - EmakiMath.smoothstep(-1.2, 1.2, edge)
                if inside < 1 {
                    let broken = EmakiMath.smoothstep(0.3, 0.75, noise(x * 0.04 + 7, (y + start) * 0.12))
                    let line = 0.15 * exp(-edge / 7) + 0.4 * exp(-edge / 1.6) * broken
                    canvas.ink(index, (1 - inside) * tone * line, bank)
                }
                if inside > 0 {
                    let deep = EmakiMath.smoothstep(0, 16, -edge)
                    let ripple = EmakiMath.smoothstep(0.57, 0.74, noise.fractal(x * 0.008, (y + start) * 0.16, 3))
                    let body = EmakiMath.mix(0.5, 0.24, deep) + ripple * EmakiMath.smoothstep(2, 7, -edge) * 0.26
                    canvas.lift(index, inside * 0.86, paper)
                    canvas.ink(index, inside * tone * body, water)
                }
            }
        }
        canvas.claimMiddles(EmakiCanvas.Box(x0: 0, y0: Double(y0), x1: EmakiCanvas.w, y1: Double(y1))) { x, y in
            let row = Int(y)
            return row >= y0 && row < y1 && shore.values[(row - y0) * width + Int(x)] < 0
        }
    }

    /// Distance from every nearby pixel to one step of the stream, less its half width.
    private func measure(
        from a: EmakiRiverPoint, to b: EmakiRiverPoint, rows: Range<Int>, shore: EmakiField, scale: EmakiField
    ) {
        let flat = 2.3, width = EmakiCanvas.width, top = Double(rows.lowerBound)
        let reach = max(a.halfWidth, b.halfWidth) + 26
        let dx = b.x - a.x, dy = (b.y - a.y) * flat, squared = dx * dx + dy * dy, length = squared == 0 ? 1 : squared
        let across = EmakiMath.span(min(a.x, b.x) - reach, max(a.x, b.x) + reach, limit: width)
        for row in EmakiMath.span(min(a.y, b.y) - reach / flat - top, max(a.y, b.y) + reach / flat - top, limit: rows.count) {
            for column in across {
                let px = Double(column) - a.x, py = (Double(row) + top - a.y) * flat
                let u = EmakiMath.clamp((px * dx + py * dy) / length), half = EmakiMath.mix(a.halfWidth, b.halfWidth, u)
                let ox = px - u * dx, oy = py - u * dy
                let distance = (ox * ox + oy * oy).squareRoot() - half, place = row * width + column
                if distance < Double(shore.values[place]) {
                    shore.values[place] = Float(distance)
                    scale.values[place] = Float(EmakiMath.clamp(half / 26, 0.25, 2))
                }
            }
        }
    }
}
