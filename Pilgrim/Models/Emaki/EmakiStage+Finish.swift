import CoreGraphics
import Foundation

extension EmakiStage {
    /// A moon that breaks the rules repaints the finished page in other inks.
    func finish(_ rule: EmakiRule) {
        switch rule {
        case .blueMoon: finishInBlue()
        case .eclipse: finishInGold()
        case .noWalks: break
        }
    }

    /// How much of the paper still shows through, and whether the walker's red hat is here.
    private func reading(_ index: Int, x: Double, y: Double) -> (light: Double, green: Double, blue: Double, isNearWalker: Bool) {
        let pixels = canvas.pixels, paper = canvas.paper
        let red = Double(pixels[index * 3]), green = Double(pixels[index * 3 + 1]), blue = Double(pixels[index * 3 + 2])
        let light = red / paper.x * 0.36 + green / paper.y * 0.44 + blue / paper.z * 0.2
        guard let pilgrim else { return (light, red - green, red - blue, false) }
        let dx = x - pilgrim.x, dy = y - pilgrim.y
        return (light, red - green, red - blue, (dx * dx + dy * dy).squareRoot() < pilgrim.reach * 1.2)
    }

    /// The whole page in blues, after the all-blue prints called aizuri-e. Only the hat stays red.
    private func finishInBlue() {
        let canvas = self.canvas, paper = canvas.paper
        canvas.rows(0..<EmakiCanvas.height) { row in
            for column in 0..<EmakiCanvas.width {
                let index = row * EmakiCanvas.width + column, here = self.reading(index, x: Double(column), y: Double(row))
                if here.isNearWalker, here.green > 0.26, here.blue > 0.26 { continue }
                let density = -log(EmakiMath.clamp(here.light, 0.03, 1))
                canvas.pixels[index * 3] = Float(paper.x * exp(-density * 1.75))
                canvas.pixels[index * 3 + 1] = Float(paper.y * exp(-density * 1.02))
                canvas.pixels[index * 3 + 2] = Float(paper.z * exp(-density * 0.42))
            }
        }
    }

    // MARK: - Gold on black

    private static let night = EmakiPigment(0.052, 0.05, 0.058)
    private static let gold = EmakiPigment(0.9, 0.7, 0.36)

    /// Gold ink on black paper, under a copper moon.
    private func finishInGold() {
        let canvas = self.canvas, noise = EmakiNoise.shared
        canvas.rows(0..<EmakiCanvas.height) { row in
            let y = Double(row)
            for column in 0..<EmakiCanvas.width {
                let x = Double(column), index = row * EmakiCanvas.width + column, here = self.reading(index, x: x, y: y)
                if here.isNearWalker, EmakiMath.smoothstep(0.26, 0.42, here.green) > 0.5 { continue }
                let density = pow(EmakiMath.clamp(1 - here.light), 0.85) * 1.18
                let gilt = EmakiMath.clamp(density * (0.78 + 0.44 * noise(x * 0.5, y * 0.5)))
                let color = self.reflectedMoon(x: x, y: y, gilt: gilt) ?? self.gilded(x: x, y: y, gilt: gilt, light: here.light)
                for channel in 0..<3 { canvas.pixels[index * 3 + channel] = Float(color[channel]) }
            }
        }
    }

    /// The copper moon again, in still water.
    private func reflectedMoon(x: Double, y: Double, gilt: Double) -> EmakiPigment? {
        guard let reflectionY, gilt < 0.5 else { return nil }
        let radius = moon.radius * EmakiCanvas.w, ripple = (EmakiNoise.shared.fractal(x * 0.01, y * 0.22, 2) - 0.5) * 40
        let dx = x + ripple - moon.x * EmakiCanvas.w, dy = y - reflectionY, away = (dx * dx + dy * dy).squareRoot()
        guard away < radius + 2 else { return nil }
        let amount = (1 - EmakiMath.smoothstep(radius - 2, radius + 2, away)) * 0.55
        return EmakiMath.mix(Self.night, EmakiPigment(0.74, 0.31, 0.17), amount) + Self.gold * (gilt * 0.5)
    }

    private func gilded(x: Double, y: Double, gilt: Double, light: Double) -> EmakiPigment {
        let noise = EmakiNoise.shared, radius = moon.radius * EmakiCanvas.w
        let dx = x - moon.x * EmakiCanvas.w, dy = y - moon.y * EmakiCanvas.h, away = (dx * dx + dy * dy).squareRoot()
        let inside = 1 - EmakiMath.smoothstep(radius - 1.4, radius + 1.4, away)
        let glow = 0.1 * exp(-max(0, away - radius) / (radius * 0.9)) * (1 - inside)
        let leaf = 0.88 + 0.16 * noise(x * 0.03, y * 0.06) + 0.06 * noise(x * 0.7, y * 0.7)
        let page = EmakiMath.mix(Self.night + EmakiPigment(1, 0.42, 0.2) * glow, Self.gold * leaf, gilt)
        guard inside > 0, light > 0.3, gilt < 0.55 else { return page }
        let sea = EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.017 + 3, y * 0.017 + 9))
        let shadow = EmakiMath.smoothstep(-radius * 0.9, radius * 0.9, dx * 0.7 + dy * 0.7)
        let copper = EmakiPigment(0.8, 0.36, 0.2) - EmakiPigment(0.42, 0.22, 0.12) * shadow - EmakiPigment(0.1, 0.06, 0.03) * sea
        return EmakiMath.mix(page, copper, inside)
    }
}
