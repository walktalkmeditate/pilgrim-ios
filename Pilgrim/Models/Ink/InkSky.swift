import Foundation

/// A moon's sky is a clearing on one side of the page. On the other the trail goes over the mountain.
extension EmakiCanvas {
    private static let reach = 520.0
    static let moonRadius = 88.0

    func paintSky(_ sky: InkPage.Sky, of page: InkPage) {
        let start = page.top - sky.top, rows = EmakiMath.span(start, start + Self.reach * 1.3, limit: Self.height)
        guard !rows.isEmpty else { return }
        let light = EmakiLight.at(sun: sky.sunElevation), copper = EmakiPigment(0.2, 0.92, 1.5), ground = EmakiGround.on(day: sky.dayOfYear), noise = EmakiNoise.shared
        let day = EmakiMath.smoothstep(-12, -2, sky.sunElevation), top = self.top
        let high = light.high.blended(ground.high, 0.45 * day), low = EmakiInk.clean(light.low.blended(ground.air, 0.5 * day + 0.1))
        let moon = InkMoon(sky, start: start)
        self.rows(rows) { row in
            let y = Double(row), below = y - start
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let open = moon.clearing(x: x, below: below, world: y + top)
                if open <= 0 { continue }
                let at = below / Self.reach + (noise.fractal(x * 0.0024, (y + top) * 0.0065) - 0.5) * 0.24
                let streak = 0.86 + 0.28 * noise(x * 0.005, (y + top) * 0.045)
                var wash = light.density * EmakiMath.smoothstep(0, 0.32, at) * pow(1 - EmakiMath.smoothstep(0.25, 1.02, at), 1.25) * streak * open
                var glow = light.glow * 0.5 * exp(-pow((at - 0.8) / 0.17, 2)) * open
                let away = moon.distance(x, y), halo = exp(-max(0, away - Self.moonRadius) / (Self.moonRadius * 1.1)) * 0.5
                let inside = 1 - EmakiMath.smoothstep(Self.moonRadius - 1.4, Self.moonRadius + 1.4, away)
                wash *= 1 - halo
                glow *= 1 - halo * 0.4
                if inside > 0 {
                    let sea = EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.02 + 3, (y + top) * 0.02 + 9)) * 0.085
                    wash = EmakiMath.mix(wash, 0.015 + sea, inside)
                    glow *= 1 - inside
                }
                self.ink(index, wash, high)
                if sky.isEclipsed, inside > 0 {
                    // The shadow of the earth lies deeper on one side.
                    let deep = EmakiMath.smoothstep(-Self.moonRadius, Self.moonRadius, (x - moon.x) * 0.7 + (y - moon.y) * 0.7)
                    self.ink(index, inside * (0.75 + 0.55 * deep), copper)
                }
                if glow > 0.002 { self.ink(index, glow, low) }
            }
        }
        if sky.sunElevation < -8 { paintStars(sky, moon, start: start) }
    }

    private func paintStars(_ sky: InkPage.Sky, _ moon: InkMoon, start: Double) {
        let r = EmakiRandom(sky.moon + 5)
        for _ in 0..<170 {
            let x = r() * Self.w, y = start + 90 + pow(r(), 1.3) * 370, radius = 0.5 + r() * r() * r() * 2.6, amount = 0.35 + r() * 0.6
            guard moon.distance(x, y) > Self.moonRadius * 1.4, moon.clearing(x: x, below: y - start, world: y + top) > 0.8 else { continue }
            paintDot(x: x, y: y, radius: radius, amount: amount, color: EmakiStage.starlight)
        }
    }

    /// The same land by moonlight. Moons and their skies keep more of their light.
    func dim(_ page: InkPage) {
        let shade = Self.shade(of: page.paper)
        let noise = EmakiNoise.shared, top = self.top, moons = page.skies.map { InkMoon($0, start: page.top - $0.top) }
        rows(0..<Self.height) { row in
            let y = Double(row)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                var glow = 0.0, sky = 0.0
                for moon in moons {
                    let away = moon.distance(x, y), below = y - moon.start
                    glow = max(glow, away < Self.moonRadius ? 0.9 : (away < 700 ? 0.4 * exp(-(away - Self.moonRadius) / 150) : 0))
                    let band = EmakiMath.smoothstep(20, 240, below) * (1 - EmakiMath.smoothstep(300, 700, below))
                    sky = max(sky, band * EmakiMath.smoothstep(120, 380, moon.beyondTrail(x)))
                }
                let cloud = 0.7 + 0.2 * noise.fractal(x * 0.004, (y + top) * 0.012, 3)
                self.ink(index, cloud * (1 - glow) * (1 - 0.5 * sky), shade)
                self.ink(index, 0.62 * (1 - glow) * (1 - sky), .indigo)
            }
        }
        guard page.paper == .constellation else { return }
        let r = EmakiRandom(page.number &* 7 &+ 15)
        for _ in 0..<235 {
            // Whole stars only, because the next page has its own.
            paintDot(x: r() * Self.w, y: 4 + r() * (Self.h - 8), radius: 0.5 + r() * r() * r() * 2.6, amount: 0.2 + r() * 0.5,
                     color: EmakiPigment(0.93, 0.9, 1))
        }
    }

    static func shade(of paper: InkPaper) -> EmakiPigment {
        paper == .constellation ? EmakiPigment(1.55, 1.5, 0.95) : EmakiPigment(1.12, 1.08, 1.04)
    }

    func fill(_ color: EmakiPigment) {
        for index in 0..<Self.width * Self.height { lift(index, 1, color) }
    }
}

/// Where the moon hangs, and how far its clearing opens.
struct InkMoon {
    let start, x, y: Double
    private let pass: Double
    private let isLeft: Bool

    init(_ sky: InkPage.Sky, start: Double) {
        self.start = start
        isLeft = sky.isMoonLeft
        x = isLeft ? 178 : 822
        y = start + 250
        pass = isLeft ? 742 : 262
    }

    func distance(_ x: Double, _ y: Double) -> Double { ((x - self.x) * (x - self.x) + (y - self.y) * (y - self.y)).squareRoot() }

    /// How far from the trail toward the moon.
    func beyondTrail(_ x: Double) -> Double { isLeft ? pass - x : x - pass }

    func clearing(x: Double, below: Double, world: Double) -> Double {
        let noise = EmakiNoise.shared
        let edge = beyondTrail(x) + (noise.fractal(x * 0.0045, world * 0.006) - 0.5) * 330 - 90 * cos(below / 95)
        let head = below - 30 + (noise.fractal(x * 0.005 + 9, world * 0.004, 3) - 0.5) * 190
        return EmakiMath.smoothstep(-20, 210, edge) * EmakiMath.smoothstep(0, 170, head)
    }
}
