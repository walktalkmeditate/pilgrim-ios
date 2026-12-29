import CoreGraphics
import Foundation

struct EmakiSky {
    var high, low: EmakiPigment
    var density, reach, glow, glowHeight: Double
}

struct EmakiMoonDisc {
    var x, y, radius: Double
    var tint: EmakiPigment?
}

struct EmakiRidge {
    var x, width, height, base, seed, tone: Double
    var pigment, foot: EmakiPigment
    var snow = 0.0, rough = 1.0, sharp = 1.0, mist = 1.0
    /// Height along the ridge, 0 at its left end and 1 at its right.
    var profile: ((Double) -> Double)?
}

extension EmakiCanvas {

    func paintSky(_ sky: EmakiSky, moon: EmakiMoonDisc) {
        let noise = EmakiNoise.shared
        let mx = moon.x * Self.w, my = moon.y * Self.h, radius = moon.radius * Self.w
        rows(0..<Self.height) { row in
            let y = Double(row)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let drift = noise.fractal(x * 0.0028, y * 0.0075) - 0.5
                let at = y / Self.h + drift * 0.13
                let streak = 0.86 + 0.28 * noise(x * 0.006, y * 0.05)
                var wash = sky.density * pow(1 - EmakiMath.smoothstep(0, sky.reach, at), 1.35) * streak
                var glow = sky.glow * exp(-pow((at - sky.glowHeight) / 0.075, 2))
                let distance = ((x - mx) * (x - mx) + (y - my) * (y - my)).squareRoot()
                let edge = radius + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6
                let inside = 1 - EmakiMath.smoothstep(edge - 1.4, edge + 1.4, distance)
                let halo = exp(-max(0, distance - radius) / (radius * 1.1)) * 0.5
                wash *= 1 - halo
                glow *= 1 - halo * 0.4
                if inside > 0 {
                    let sea = EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.017 + 3, y * 0.017 + 9)) * 0.085
                    wash = EmakiMath.mix(wash, 0.015 + sea, inside)
                    glow *= 1 - inside
                    if let tint = moon.tint {
                        self.ink(index, inside * 0.24 * (0.85 + 0.3 * noise(x * 0.03, y * 0.03)), tint)
                    }
                }
                self.ink(index, wash, sky.high)
                if glow > 0.002 { self.ink(index, glow, sky.low) }
            }
        }
    }

    /// How high the ridge stands above its base in every column.
    private func ridgeLine(_ ridge: EmakiRidge, from x0: Int, to x1: Int) -> [Double] {
        let noise = EmakiNoise.shared, seed = ridge.seed
        let half = ridge.sharp * 0.5
        let steep = EmakiMath.mix(1.05, 1.9, half), plain = EmakiMath.mix(0.8, 0.42, half)
        let jagged = EmakiMath.mix(0.24, 0.66, half), stretch = (ridge.width / 300).squareRoot()
        var top = [Double](repeating: 0, count: x1 - x0 + 1)
        for column in x0...x1 {
            let x = Double(column), u = (x - ridge.x) / ridge.width
            // Beyond the half width the reference gets NaN here and draws nothing.
            let envelope = pow(max(0, 1 - pow(abs(u), 1.25)), steep)
            let shape = ridge.profile?(EmakiMath.clamp((u + 1) / 2)) ?? 1
            let fold = 1 - abs(2 * noise.fractal(x * 0.0105 / stretch + seed, seed * 1.7, 5) - 1)
            let fine = (noise.fractal(x * 0.055 + seed * 3, seed) - 0.5) * 0.11 * ridge.rough
            let rise = envelope * (plain + jagged * fold) * shape + fine * envelope
            top[column - x0] = Double(Float(ridge.height * EmakiMath.clamp(rise, 0, 1.4)))
        }
        return top
    }

    /// Dark crest, washed body with fold marks, foot lost in mist.
    func paintRidge(_ ridge: EmakiRidge) {
        let noise = EmakiNoise.shared, seed = ridge.seed, h = ridge.height, paper = self.paper, top = self.top
        let mist = ridge.mist * damp
        let x0 = max(0, Int(ridge.x - ridge.width)), x1 = min(Self.width - 1, Int(ridge.x + ridge.width))
        guard x1 >= x0 else { return }
        let peaks = ridgeLine(ridge, from: x0, to: x1)
        let foot = ridge.base + h * 0.1, tail = 26 + h * 0.42
        let highest = ridge.base - (peaks.max() ?? 0)
        let firstRow = max(0, Int((highest - 1).rounded(.down))), lastRow = min(Self.height - 1, Int(foot + tail))
        guard lastRow >= firstRow else { return }
        rows(firstRow..<(lastRow + 1)) { row in
            let y = Double(row)
            for column in x0...x1 {
                let place = column - x0, crestY = ridge.base - peaks[place]
                if y < (crestY - 1).rounded(.down) { continue }
                let x = Double(column), v = y - crestY, index = row * Self.width + column
                let side = 1 - EmakiMath.smoothstep(0.7, 1, abs((x - ridge.x) / ridge.width))
                let cover = EmakiMath.smoothstep(-1, 1.2, v) * side
                if cover <= 0 { continue }
                let hasSlope = column > x0 + 6 && column < x1 - 6
                let slope = hasSlope ? (peaks[place + 6] - peaks[place - 6]) / 12 : 0
                let f = EmakiMath.clamp(v / max(30, h * 1.02)), whole = foot - crestY, q = v / whole
                let drift = noise.fractal(x * 0.0045 + seed, (y + top) * 0.013, 3)
                let fade = 1 - EmakiMath.smoothstep(0.2 + 0.42 * drift, 0.6 + 0.52 * drift, f * mist)
                let gone = 1 - EmakiMath.smoothstep(0.92, 1 + tail / whole, q + (drift - 0.5) * 0.5)
                self.lift(index, cover * gone, paper)
                if q >= 1 { continue }
                let sx = x + v * slope * 0.55 + (noise.fractal(x * 0.02, (y + top) * 0.012, 2) - 0.5) * 34
                let crease = 1 - abs(2 * noise.fractal(sx * 0.021 + seed * 5, v * 0.0055 + seed) - 1)
                let stroke = EmakiMath.smoothstep(0.7, 0.97, crease) * (0.35 + 0.65 * noise(sx * 0.16, v * 0.035))
                let dry = 0.72 + 0.56 * noise(x * 0.33, (y + top) * 0.11 + seed)
                let lit = EmakiMath.clamp(0.62 + slope * 0.55, 0.22, 1.15)
                var crest = exp(-v / (2.2 + h * 0.01)) * (0.45 + 0.8 * noise(x * 0.035 + seed, 3))
                var body = (0.2 + 0.3 * lit) * exp(-v / (h * 0.55)) + stroke * 0.62 * lit
                if ridge.snow > 0 {
                    let line = ridge.snow * h * (0.26 + 0.42 * noise.fractal(x * 0.018 + seed, v * 0.012, 3))
                    let bare = EmakiMath.smoothstep(line * 0.72, line * 1.12, v)
                    body = body * bare + stroke * 0.16 * (1 - bare) * lit
                    crest *= 0.34
                }
                let sunk = 1 - EmakiMath.smoothstep(0.45, 0.97, q + (drift - 0.5) * 0.35)
                let density = ridge.tone * (crest * 1.25 + body) * dry * fade * cover * sunk
                let turn = EmakiMath.smoothstep(0.12, 0.75, f)
                self.ink(index, density * (1 - turn * 0.72), ridge.pigment)
                self.ink(index, density * turn * 1.05, ridge.foot)
            }
        }
        claimMiddles(Box(x0: Double(x0), y0: highest, x1: Double(x1), y1: ridge.base)) { x, y in
            let place = Int(x) - x0
            return peaks.indices.contains(place) && y >= ridge.base - peaks[place] && y <= ridge.base
        }
    }

    func paintMist(at y: Double, height: Double, amount: Double, seed: Double = 0) {
        let noise = EmakiNoise.shared, paper = self.paper, top = self.top
        let from = max(0, Int(y - height * 2.4)), to = min(Self.height, Int((y + height * 2.4).rounded(.up)))
        guard to > from else { return }
        rows(from..<to) { row in
            for column in 0..<Self.width {
                let drift = noise.fractal(Double(column) * 0.004 + seed, (Double(row) + top) * 0.011, 3) - 0.5
                let q = (Double(row) - y) / height + drift * 1.7
                self.lift(row * Self.width + column, amount * exp(-q * q * 1.5), paper)
            }
        }
    }

    func paintDot(x: Double, y: Double, radius: Double, amount: Double, color: EmakiPigment) {
        var row = max(0, Int(y - radius - 1))
        while Double(row) < min(Self.h, y + radius + 2) {
            var column = max(0, Int(x - radius - 1))
            while Double(column) < min(Self.w, x + radius + 2) {
                let dx = Double(column) - x, dy = Double(row) - y
                let edge = EmakiMath.smoothstep(radius - 0.8, radius + 0.8, (dx * dx + dy * dy).squareRoot())
                lift(row * Self.width + column, amount * (1 - edge), color)
                column += 1
            }
            row += 1
        }
    }
}
