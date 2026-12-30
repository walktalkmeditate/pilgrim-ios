import CoreGraphics
import Foundation

/// Where the land begins, and what time and rare moons do to it.
extension InkPainter {
    /// The last of the trail, from beside the house around to its door.
    static func bend(to door: InkPage.Door?, of page: InkPage) -> [EmakiRiverPoint] {
        guard let door, page.trailFrom <= door.bend else { return [] }
        let x = page.trail(at: door.bend), slope = page.trail(at: door.bend + 9) - x, noise = EmakiNoise.shared
        let from = CGPoint(x, page.top - door.bend), to = CGPoint(door.x + 4, page.top - door.up + 9)
        let first = CGPoint(x - slope * 7, from.y + 78), second = CGPoint(EmakiMath.mix(x, door.x, 0.72), to.y + 62)
        return (1...30).map { step in
            let t = Double(step) / 30, u = 1 - t
            let (a, b, c, d) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return EmakiRiverPoint(
                x: from.x * a + first.x * b + second.x * c + to.x * d, y: from.y * a + first.y * b + second.y * c + to.y * d,
                halfWidth: 8.5 * (0.7 + 0.7 * noise(Double(step) * 0.08, 4)))
        }
    }

    static func paintDoorstep(_ door: InkPage.Door, of page: InkPage, on stage: EmakiStage) {
        let isNight = page.paper != .light, y = page.top - door.up
        guard y > -80, y - 260 < EmakiCanvas.h else { return }
        stage.ground = .on(day: door.dayOfYear)
        stage.veiled(isNight ? nightWater : paper) {
            stage.veiled(land(on: page.paper)) {
                stage.canvas.paintRidge(EmakiRidge(
                    x: door.x, width: 210, height: 40, base: y + 10, seed: 4.7, tone: 0.55, pigment: stage.ground.land, foot: stage.ground.foot, rough: 1.4,
                    sharp: 0.1, mist: 0.7))
            }
            stage.paintHouse(x: door.x, y: y, height: 168, isNight: isNight)
        }
    }
}

extension EmakiStage {
    /// A small house under a deep roof, with the door open and light in it.
    fileprivate func paintHouse(x: Double, y: Double, height h: Double, isNight: Bool) {
        let box = EmakiCanvas.Box(x0: x - h * 1.3, y0: y - h * 1.6, x1: x + h * 1.3, y1: y + h * 0.4)
        func at(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x + u * h, y - v * h) }
        func rect(_ u: Double, _ v: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: x + u * h, y: y - (v + height) * h, width: width * h, height: height * h)
        }
        if isNight { paintVeil(x: x, y: y - h * 0.5, radiusX: h * 0.9, radiusY: h * 0.6, amount: 0.4) }
        paintSolid(CGPath(rect: rect(-0.44, 0, 0.88, 0.46), transform: nil), .rust.blended(.sumi, 0.35), 0.4, edge: h * 0.014, box)
        // Light in the door and in the window, and a little of it on the ground.
        brush.setAlpha(1)
        brush.fill(rect(-0.1, 0, 0.21, 0.36))
        brush.fill(rect(0.2, 0.16, 0.16, 0.15))
        canvas.wipe(EmakiPigment(1, 0.84, 0.52), 1, box)
        brush.setAlpha(0.5)
        ellipse(x, y + h * 0.05, h * 0.2, h * 0.055)
        canvas.wipe(EmakiPigment(1, 0.87, 0.6), 0.8, box)
        for u in [-0.44, -0.1, 0.11, 0.44] { taper([at(u, 0), at(u, 0.46)], from: h * 0.024, to: h * 0.024) }
        taper([at(0.28, 0.16), at(0.28, 0.31)], from: h * 0.014, to: h * 0.014)
        taper([at(0.2, 0.235), at(0.36, 0.235)], from: h * 0.014, to: h * 0.014)
        taper([at(-0.1, 0.36), at(0.11, 0.36)], from: h * 0.018, to: h * 0.018)
        taper([at(-0.5, 0.005), at(-0.1, 0.005)], from: h * 0.04, to: h * 0.04)
        taper([at(0.11, 0.005), at(0.5, 0.005)], from: h * 0.04, to: h * 0.04)
        canvas.press(.sumi.blended(.rust, 0.35), 1.2, box, grain: 0.2)
        let roof = CGMutablePath()
        roof.move(to: at(-0.7, 0.38))
        roof.addQuadCurve(to: at(-0.12, 1), control: at(-0.34, 0.62))
        roof.addQuadCurve(to: at(0.12, 1), control: at(0, 1.03))
        roof.addQuadCurve(to: at(0.7, 0.38), control: at(0.34, 0.62))
        roof.addQuadCurve(to: at(-0.7, 0.38), control: at(0, 0.5))
        roof.closeSubpath()
        paintSolid(roof, .rust.blended(.sumi, 0.6), 0.95, edge: h * 0.018, box)
        // Straw, laid from the ridge down.
        for step in -6...6 where step != 0 {
            let u = Double(step) / 6
            brush.setAlpha(0.4)
            taper(curve(at(u * 0.1, 0.96), at(u * 0.3, 0.66), at(u * 0.6, 0.44 + 0.03 * (1 - abs(u)))), from: h * 0.006, to: h * 0.014)
        }
        canvas.press(.sumi, 0.7, box, grain: 0.3)
    }
}

extension EmakiCanvas {
    /// The whole land of a moon in other inks. It stays as light or dark as it was, or the words on it could not be read.
    func retint(_ rare: InkPage.Rare, of page: InkPage) {
        let noise = EmakiNoise.shared, top = self.top, isLight = page.paper == .light, reach = 150.0
        let rows = EmakiMath.span(page.top - rare.top - reach * 2, page.top - rare.foot + reach * 2, limit: Self.height)
        let moons = page.skies.filter(\.isEclipsed).map { InkMoon($0, start: page.top - $0.top) }
        let thin = rare.rule == .blueMoon ? EmakiPigment(1.75, 1.02, 0.42) : EmakiPigment(0.62, 0.95, 1.9)
        let glow = rare.rule == .blueMoon ? EmakiPigment(0.62, 0.98, 1.6) : EmakiPigment(1.28, 1.0, 0.56)
        self.rows(rows) { row in
            let y = Double(row), up = page.top - y
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let ragged = (noise.fractal(x * 0.004, (y + top) * 0.006) - 0.5) * 320
                var amount = EmakiMath.smoothstep(rare.foot - reach, rare.foot + reach, up + ragged) * (1 - EmakiMath.smoothstep(rare.top - reach, rare.top + reach, up + ragged))
                guard amount > 0.003 else { continue }
                let red = Double(self.pixels[index * 3]), green = Double(self.pixels[index * 3 + 1]), blue = Double(self.pixels[index * 3 + 2])
                // The copper of the moon stays, and so does the light in a window.
                for moon in moons where moon.distance(x, y) < Self.moonRadius + 2 { amount *= 1 - EmakiMath.smoothstep(0.08, 0.2, red - green) }
                amount *= 1 - EmakiMath.smoothstep(0.26, 0.4, red - blue) * EmakiMath.smoothstep(0.84, 0.94, red)
                if isLight {
                    let paper = InkPainter.paper, light = red / paper.x * 0.36 + green / paper.y * 0.44 + blue / paper.z * 0.2
                    var density = -log(EmakiMath.clamp(light, 0.03, 1))
                    // Black behind the copper moon, and no brown.
                    if rare.rule == .eclipse { density += max(0, density - 0.75) * 1.8 }
                    self.lift(index, amount, EmakiPigment(paper.x * exp(-density * thin.x), paper.y * exp(-density * thin.y), paper.z * exp(-density * thin.z)))
                } else {
                    self.lift(index, amount * 0.6, glow * (red * 0.3 + green * 0.59 + blue * 0.11))
                }
            }
        }
    }

    /// Half a disc at the edge, and light that widens on its way across the trail.
    func paintSun(_ sun: InkPage.Sun, of page: InkPage) {
        guard let color = EmakiAlmanac.turningColor(sun.turning) else { return }
        let noise = EmakiNoise.shared, y0 = page.top - sun.up, isLight = page.paper == .light, radius = 56.0
        // Exactly the app's color on white paper. A cleaner pigment would be too loud here.
        let pigment = EmakiPigment(-log(color[0] / 255), -log(color[1] / 255), -log(color[2] / 255))
        let glow = EmakiPigment(color[0], color[1], color[2]) * (0.72 / 255) + EmakiPigment(0.28, 0.28, 0.25)
        let inward = sun.x > 500 ? -1.0 : 1.0, fall = (sun.up - sun.reach) / 750
        rows(EmakiMath.span(y0 - InkPage.Sun.light, y0 + InkPage.Sun.light, limit: Self.height)) { row in
            let y = Double(row)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column, away = (x - sun.x) * inward, down = y - y0
                let distance = (away * away + down * down).squareRoot()
                let disc = 1 - EmakiMath.smoothstep(radius - 1.6, radius + 1.6, distance), halo = exp(-max(0, distance - radius) / 46) * 0.5
                // One broad light, broken into rays by the mist.
                let across = (down - away * fall) / (44 + away * 0.17)
                let rays = 0.25 + 1.5 * EmakiMath.smoothstep(0.3, 0.72, noise.fractal(across * 1.9 + 7, away * 0.0011, 3))
                let beam = exp(-across * across * 0.9) * rays * (1 - EmakiMath.smoothstep(380, 980, away)) * 0.4
                let light = min(1, max(halo, beam) * (1 - disc))
                if isLight {
                    self.ink(index, light * 0.7 + disc, pigment)
                } else {
                    self.lift(index, light * 0.55 + disc * 0.88, glow)
                }
            }
        }
    }

    /// Paper grows warmer and paler with the years.
    func grow(old page: InkPage) {
        guard page.years > 0 || !page.turns.isEmpty else { return }
        let noise = EmakiNoise.shared, top = self.top, isLight = page.paper == .light
        let pale = isLight ? EmakiPigment(0.965, 0.915, 0.8) : EmakiPigment(0.42, 0.37, 0.33)
        rows(0..<Self.height) { row in
            let y = Double(row)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let age = page.age(at: page.top - y + (noise.fractal(x * 0.003, (y + top) * 0.003) - 0.5) * 300)
                guard age > 0 else { continue }
                // Never evenly, as paper does not.
                let spots = 0.8 + 0.4 * noise.fractal(x * 0.006 + 40, (y + top) * 0.006, 3)
                self.lift(index, age * 0.03 * spots, pale)
                if isLight { self.ink(index, age * 0.024 * spots, EmakiPigment(0.05, 0.35, 1.1)) }
            }
        }
    }
}
