import CoreGraphics
import Foundation

extension EmakiStage {

    // MARK: - Broad, bare and ginkgo

    func paintCrown(_ dress: GreatTree, at foot: CGPoint, height h: Double, leaning: Double) {
        var tips: [CGPoint] = []
        if dress.kind == .ginkgo {
            sketchGinkgo(at: foot, height: h, tips: &tips)
        } else {
            let tall = h * (0.92 + r() * 0.12), angle = -1.57 + leaning * (0.08 + r() * 0.22)
            sketchTrunk(from: foot, height: tall, r, tips: &tips, angle: angle)
        }
        sketchRoots(at: foot, RootSpread(count: 7, knee: 13, toe: 34, drop: 9, rise: h * 0.05, thickness: h * 0.022))
        canvas.press(.sumi, dress.isCold ? 1.2 : 1.05, grain: 0.2)
        if !dress.isCold { paintLeaves(dress.pigment, on: tips, height: h) }
    }

    /// Wash, then lit clusters, then single leaves.
    private func paintLeaves(_ pigment: EmakiPigment, on tips: [CGPoint], height h: Double) {
        let passes: [(count: Int, size: Double, spread: Double, alpha: Double, strength: Double)] = [
            (1, 0.085, 0.07, 0.045, 0.45), (2, 0.026, 0.08, 0.11, 0.55), (5, 0.008, 0.095, 0.55, 0.62)
        ]
        for pass in passes {
            for tip in tips {
                for _ in 0..<pass.count {
                    let q = h * pass.size * (0.45 + r() * 0.9)
                    brush.setAlpha(pass.alpha)
                    let x = tip.x + (r() + r() - 1) * h * pass.spread, y = tip.y + (r() + r() - 1) * h * pass.spread
                    ellipse(x, y, q, q * 0.8, turn: r() * 3)
                }
            }
            canvas.press(pigment, pass.strength, grain: 0.35)
            if pass.count == 2 { liftLightLeaves(pigment, on: tips, height: h) }
        }
    }

    private func liftLightLeaves(_ pigment: EmakiPigment, on tips: [CGPoint], height h: Double) {
        for tip in tips {
            for _ in 0..<3 {
                let q = h * 0.013 * (0.5 + r())
                brush.setAlpha(0.55)
                let x = tip.x + (r() + r() - 1) * h * 0.085, y = tip.y + (r() + r() - 1) * h * 0.075 - h * 0.01
                ellipse(x, y, q, q * 0.8, turn: r() * 3)
            }
        }
        let light = EmakiPigment(exp(-pigment.x * 0.3), exp(-pigment.y * 0.3), exp(-pigment.z * 0.3))
        canvas.wipe(canvas.paper.blended(light, 0.75), 0.85)
    }

    func paintFallenLeaves(_ pigment: EmakiPigment, under foot: CGPoint, height h: Double) {
        for _ in 0..<130 {
            let q = r(), radius = 2 + r() * 3.4, isFalling = r() < 0.3
            brush.setAlpha(0.65)
            let x = foot.x + (r() + r() - 1) * EmakiCanvas.w * 0.46
            let y = isFalling ? foot.y - r() * h * 0.5 : foot.y + 10 + q * 60
            ellipse(x, y, radius * 1.25, radius * 0.7, turn: r() * 3)
        }
        canvas.press(pigment, 0.9)
    }

    private struct RootSpread {
        let count: Int
        let knee, toe, drop, rise, thickness: Double
    }

    private func sketchRoots(at foot: CGPoint, _ roots: RootSpread) {
        for index in 0..<roots.count {
            let side = Double(index) - Double(roots.count - 1) / 2
            let root = curve(
                CGPoint(foot.x, foot.y - roots.rise), CGPoint(foot.x + side * roots.knee, foot.y - 2),
                CGPoint(foot.x + side * roots.toe, foot.y + roots.drop + r() * 6))
            taper(root, from: roots.thickness, to: 2)
        }
    }

    /// Ginkgo: a tall flame of a tree.
    private func sketchGinkgo(at foot: CGPoint, height h: Double, tips: inout [CGPoint]) {
        brush.setAlpha(1)
        let spine = curve(foot, CGPoint(foot.x + 14, foot.y - h * 0.5), CGPoint(foot.x + (r() - 0.5) * 40, foot.y - h * 1.12), steps: 24)
        taper(spine, from: h * 0.06, to: 2)
        for index in 0..<17 {
            let q = 0.24 + 0.72 * Double(index) / 17 + (r() - 0.5) * 0.04, a = spine[max(0, min(24, Int(q * 24)))]
            let side: Double = index % 2 == 1 ? 1 : -1, flame = pow(sin(.pi * EmakiMath.clamp(0.2 + q * 0.74)), 0.8)
            let length = h * 0.33 * flame * (0.55 + r() * 0.6)
            let end = CGPoint(a.x + side * length, a.y - length * (0.75 + r() * 0.6))
            let bend = CGPoint(a.x + side * length * (0.35 + r() * 0.3), a.y - length * r() * 0.3)
            let limb = curve(a, bend, end)
            taper(limb, from: h * 0.019 * (1.2 - q), to: 1)
            for step in [4, 7, 10] {
                let from = limb[step]
                let twig = CGPoint(from.x + side * length * (0.1 + r() * 0.25), from.y - length * (0.25 + r() * 0.3))
                taper(curve(from, CGPoint(EmakiMath.mix(from.x, twig.x, 0.6), from.y), twig, steps: 5), from: h * 0.007, to: 0.8)
                for _ in 0..<7 { tips.append(CGPoint(twig.x + (r() - 0.5) * h * 0.09, twig.y + (r() - 0.5) * h * 0.09)) }
            }
            for step in 2..<13 {
                for _ in 0..<2 {
                    tips.append(CGPoint(limb[step].x + (r() - 0.5) * h * 0.11, limb[step].y + (r() - 0.5) * h * 0.11))
                }
            }
        }
    }

    // MARK: - Pine

    /// An old pine, leaning out, its needles in level clouds.
    func paintGreatPine(at foot: CGPoint, height h: Double, leaning d: Double, isSnowy: Bool) {
        let x = foot.x, y = foot.y, waist = CGPoint(x + d * h * 0.17, y - h * 0.44)
        let spine = curve(foot, CGPoint(x - d * h * 0.02, y - h * 0.26), waist, steps: 14)
            + curve(waist, CGPoint(x + d * h * 0.36, y - h * 0.64), CGPoint(x + d * h * 0.1, y - h * 0.88), steps: 14).dropFirst()
        brush.setAlpha(1)
        taper(spine, from: h * 0.088, to: h * 0.018)
        sketchRoots(at: foot, RootSpread(count: 6, knee: 16, toe: 42, drop: 10, rise: h * 0.06, thickness: h * 0.028))
        let clouds = sketchPineLimbs(on: spine, height: h, leaning: d)
        canvas.press(.sumi.blended(.rust, 0.22), 1.15, grain: 0.28)
        paintBark(on: spine, height: h)
        for cloud in clouds { paintNeedles(cloud, isSnowy: isSnowy) }
    }

    private struct NeedleCloud { let x, y, width: Double }

    private func sketchPineLimbs(on spine: [CGPoint], height h: Double, leaning d: Double) -> [NeedleCloud] {
        let limbs = [
            (8, d * 0.4, -0.05, 0.19), (12, -d * 0.36, -0.09, 0.2), (15, d * 0.3, -0.1, 0.16), (18, -d * 0.3, -0.07, 0.17),
            (21, d * 0.2, -0.1, 0.15), (24, -d * 0.17, -0.09, 0.15), (28, 0, -0.03, 0.16)
        ]
        var clouds: [NeedleCloud] = []
        for (step, dx, dy, width) in limbs {
            let a = spine[min(step, spine.count - 1)], b = CGPoint(a.x + dx * h * (0.85 + r() * 0.3), a.y + dy * h)
            let limb = curve(a, CGPoint((a.x + b.x) / 2, a.y + (r() - 0.3) * h * 0.05), b)
            taper(limb, from: h * 0.026, to: h * 0.008)
            clouds.append(NeedleCloud(x: b.x, y: b.y, width: width * h * (0.85 + r() * 0.3)))
            if abs(dx) > 0.25 {
                let middle = CGPoint(EmakiMath.mix(a.x, b.x, 0.5), EmakiMath.mix(a.y, b.y, 0.5) - h * 0.05)
                clouds.append(NeedleCloud(x: middle.x, y: middle.y, width: width * h * 0.62))
            }
        }
        return clouds.enumerated().sorted { ($0.element.y, $0.offset) < ($1.element.y, $1.offset) }.map(\.element)
    }

    private func paintBark(on spine: [CGPoint], height h: Double) {
        for _ in 0..<130 {
            let a = spine[Int(r() * 20)]
            brush.setAlpha(0.5)
            let center = CGAffineTransform(translationX: a.x + (r() - 0.5) * h * 0.05, y: a.y).rotated(by: 0.4)
                .scaledBy(x: h * 0.009, y: h * 0.013)
            let scale = CGMutablePath()
            scale.addArc(center: .zero, radius: 1, startAngle: 0, endAngle: 5, clockwise: false, transform: center)
            brush.setLineWidth(1.2)
            brush.addPath(scale)
            brush.strokePath()
        }
        canvas.press(.sumi, 0.8)
    }

    private func paintNeedles(_ cloud: NeedleCloud, isSnowy: Bool) {
        let w = cloud.width, x = cloud.x, y = cloud.y
        let box = EmakiCanvas.Box(x0: x - w * 1.5, y0: y - w, x1: x + w * 1.5, y1: y + w)
        func puffs(_ count: Int, alpha: Double, rise: Double) {
            for _ in 0..<count {
                let o = r() * 2 - 1
                brush.setAlpha(alpha)
                ellipse(x + o * w * 0.85, y - (1 - o * o) * w * rise * r(), w * 0.24, w * 0.11)
            }
        }
        puffs(26, alpha: 0.5, rise: 0.22)
        canvas.wipe(canvas.paper, 0.75, box)
        puffs(22, alpha: 0.13, rise: 0.2)
        canvas.press(.matsu.blended(ground.land, isSnowy ? 0.5 : 0.15), 0.9, box, grain: 0.4)
        for _ in 0..<330 {
            let o = (r() + r() - 1) * 1.02, px = x + o * w
            let py = y + (r() - 0.5) * w * 0.1 - (1 - o * o) * w * 0.26 * r()
            let angle = -1.57 + o * 0.95 + (r() - 0.5) * 0.6, length = w * (0.09 + r() * 0.1)
            brush.setAlpha(0.35 + r() * 0.55)
            taper([CGPoint(px, py), CGPoint(px + cos(angle) * length, py + sin(angle) * length)], from: 1.7, to: 0.7)
        }
        canvas.press(.matsu.blended(.sumi, 0.35), 1.2, box)
        guard isSnowy else { return }
        for _ in 0..<16 {
            let o = r() * 2 - 1
            brush.setAlpha(0.9)
            ellipse(x + o * w * 0.8, y - (1 - o * o) * w * 0.3 - w * 0.05, w * 0.17, w * 0.035)
        }
        canvas.wipe(EmakiPigment(0.985, 0.985, 0.975), 0.95, box)
    }

    // MARK: - Willow

    func paintGreatWillow(at foot: CGPoint, height h: Double, leaning d: Double) {
        let x = foot.x, y = foot.y
        let spine = curve(foot, CGPoint(x - d * h * 0.05, y - h * 0.4), CGPoint(x + d * h * 0.13, y - h * 0.72), steps: 16)
        brush.setAlpha(1)
        taper(spine, from: h * 0.08, to: h * 0.026)
        sketchRoots(at: foot, RootSpread(count: 6, knee: 15, toe: 38, drop: 9, rise: h * 0.06, thickness: h * 0.026))
        var limbs: [[CGPoint]] = []
        for index in 0..<15 {
            let u = r(), a = spine[8 + Int(r() * 8)]
            let q = EmakiMath.clamp((Double(index) + 0.5) / 15 * 2 - 1 + (r() - 0.5) * 0.14, -1, 1)
            let top = y - h * (1 - q * q * 0.22 + (r() - 0.5) * 0.1)
            let b = CGPoint(a.x + q * h * (0.36 + r() * 0.12), top + h * 0.1 * abs(q))
            let limb = curve(a, CGPoint(EmakiMath.mix(a.x, b.x, 0.55 + u * 0.2), top - h * 0.03), b, steps: 14)
            if index % 2 == 0 { taper(limb, from: h * 0.017, to: 1) }
            limbs.append(limb)
        }
        canvas.press(.sumi, 1.1, grain: 0.25)
        for (count, alpha, strength) in [(420, 0.5, 0.55), (330, 0.75, 1.0)] {
            for _ in 0..<count { sketchWithy(from: limbs, floor: y - 14, height: h, leaning: d, alpha: alpha) }
            canvas.press(.matsu.blended(.ochre, strength > 0.8 ? 0.22 : 0.5), strength, grain: 0.35)
        }
    }

    /// One hanging branch and its leaves.
    private func sketchWithy(from limbs: [[CGPoint]], floor: Double, height h: Double, leaning d: Double, alpha: Double) {
        let limb = limbs[Int(r() * 15)], a = limb[5 + Int(r() * 10)]
        let length = h * (0.3 + r() * 0.42), sway = (r() - 0.5) * h * 0.05 + d * h * 0.035, end = min(floor, a.y + length)
        let knee = CGPoint(a.x + sway * 0.4, EmakiMath.mix(a.y, end, 0.35))
        let withy = curve(a, CGPoint(a.x + (r() - 0.5) * h * 0.05, a.y - h * 0.015), knee, steps: 5)
            + curve(knee, CGPoint(a.x + sway * 0.7, EmakiMath.mix(a.y, end, 0.7)), CGPoint(a.x + sway * 1.6, end), steps: 6)
        brush.setAlpha(alpha * (0.5 + r() * 0.5))
        taper(withy, from: 1.3, to: 0.6)
        for step in 3..<13 {
            let from = withy[min(step, withy.count - 1)]
            for side in [-1.0, 1.0] {
                let leaf = h * 0.02 * (0.6 + r() * 0.6)
                taper([from, CGPoint(from.x + side * leaf * 0.5, from.y + leaf)], from: 2.6, to: 0.5)
            }
        }
    }
}
