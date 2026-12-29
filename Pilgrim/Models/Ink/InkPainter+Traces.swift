import CoreGraphics
import Foundation

/// What walks left on the land. Whatever is drawn here must come out the same on both sheets that show it, so all chance comes
/// from the walk and none from the sheet.
extension EmakiStage {
    /// `land` is what the land looks like here with nothing on it, by day or by night.
    func paint(_ mark: InkPage.Mark, y: Double, on land: EmakiPigment, isNight: Bool) {
        let x = mark.x, h = mark.height, r = EmakiRandom(mark.seed), kind = mark.trace.kind
        veiled(land) { paintMound(under: mark, y: y) }
        if isNight, [.pines, .stoneGate, .staffs].contains(kind) {
            // Moonlight behind it, or it would be dark on dark.
            paintVeil(x: x, y: y - h * 0.5, radiusX: h * 0.5, radiusY: h * 0.42, amount: 0.45)
        }
        switch kind {
        case .redGate: paintGate(x: x, y: y, height: h * 0.82, tone: 0.9)
        case .stoneGate: paintGate(x: x, y: y, height: h * 0.82, tone: isNight ? 0.45 : 0.8, pigment: .slate.blended(.sumi, 0.3))
        case .cairn: paintCairn(mark.trace.amount, x: x, y: y, height: h * 0.62, r)
        case .staffs: paintStaffs(x: x, y: y, height: h * 0.72)
        case .teahouse: paintTeahouse(x: x, y: y, height: h * 0.72, r)
        // Its crown reaches a fifth higher than its height.
        case .redTree: paintBlossom(x: x, y: y, height: h * 0.82, r, pigment: .leafRed)
        case .goldenTree: paintBlossom(x: x, y: y, height: h * 0.82, r, pigment: EmakiPigment(0.14, 0.44, 1.2))
        case .pines: paintPines(x: x, y: y, height: h * 0.92, r)
        case .paper: paintTiedPaper(x: x, y: y, height: h * 0.85, r)
        case .flowers:
            paintVeil(x: x, y: y - 6, radiusX: 70, radiusY: 26, amount: 0.7)
            paintFlowers(mark.trace.colors, at: CGPoint(x, y - 4), scale: h / 110, share: 1, r)
        case .stones: paintStones(mark.trace.amount, x: x, y: y, scale: min(h / 75, 145 / Double(24 * max(3, mark.trace.amount))), r)
        case .lantern: paintStoneLantern(x: x, y: y, height: h * 0.56)
        }
    }

    /// Everything stands on something.
    private func paintMound(under mark: InkPage.Mark, y: Double) {
        canvas.paintRidge(EmakiRidge(
            x: mark.x, width: 140, height: 32, base: y + 9, seed: Double(mark.seed % 971) * 0.37, tone: 0.6, pigment: ground.land,
            foot: ground.foot, rough: 1.6, sharp: 0.1, mist: 0.7))
    }

    private func box(_ x: Double, _ y: Double, _ reach: Double) -> EmakiCanvas.Box {
        EmakiCanvas.Box(x0: x - reach, y0: y - reach * 1.5, x1: x + reach, y1: y + reach * 0.4)
    }

    /// Clears the paper under a shape and paints it as one loaded brush, with an edge.
    private func paintSolid(_ path: CGPath, _ pigment: EmakiPigment, _ strength: Double, edge: Double, _ box: EmakiCanvas.Box) {
        brush.setAlpha(1)
        brush.addPath(path)
        brush.fillPath()
        canvas.wipe(canvas.paper, 0.95, box)
        brush.setAlpha(0.6)
        brush.addPath(path)
        brush.fillPath()
        canvas.press(pigment, strength, box, grain: 0.4)
        brush.setAlpha(0.8)
        brush.setLineWidth(edge)
        brush.addPath(path)
        brush.strokePath()
        canvas.press(.sumi, 0.9, box, grain: 0.3)
    }

    // MARK: - Pines, and a tree with paper tied to it

    private func paintPines(x: Double, y: Double, height h: Double, _ r: EmakiRandom) {
        for (offset, size) in [(-0.38, 0.62), (-0.12, 1.0), (0.16, 0.84), (0.42, 0.56)] {
            canvas.sketchPine(x: x + offset * h, y: y, height: size * h, r, lean: (r() - 0.5) * 0.3)
        }
        canvas.press(ground.land, 1.3, box(x, y, h), grain: 0.35)
    }

    private func paintTiedPaper(x: Double, y: Double, height h: Double, _ r: EmakiRandom) {
        var tips: [CGPoint] = []
        paintVeil(x: x, y: y - h * 0.6, radiusX: h * 0.5, radiusY: h * 0.4, amount: 0.7)
        sketchTrunk(from: CGPoint(x, y), height: h, r, tips: &tips)
        canvas.press(.sumi, 0.95, box(x, y, h))
        // Low branches, where a hand can reach them.
        let reachable = tips.filter { $0.y > y - h * 0.86 && abs($0.x - x) > h * 0.08 }, step = max(1, reachable.count / 6)
        for tip in stride(from: 0, to: reachable.count, by: step).prefix(6).map({ reachable[$0] }) {
            let long = h * (0.15 + r() * 0.05), wide = h * 0.05, turn = (r() - 0.5) * 0.5, strip = CGMutablePath()
            var place = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: turn)
            strip.addRect(CGRect(x: -wide / 2, y: 0, width: wide, height: long), transform: place)
            place = place.rotated(by: 0.5)
            strip.addRect(CGRect(x: -wide * 0.4, y: 0, width: wide * 0.8, height: long * 0.7), transform: place)
            brush.setAlpha(1)
            brush.addPath(strip)
            brush.fillPath()
            canvas.wipe(EmakiPigment(0.99, 0.985, 0.965), 1, box(x, y, h))
            brush.setAlpha(0.9)
            brush.setLineWidth(max(1.2, h * 0.01))
            brush.addPath(strip)
            brush.strokePath()
            canvas.press(.sumi, 0.9, box(x, y, h))
            brush.setAlpha(1)
            ellipse(tip.x, tip.y, h * 0.028, h * 0.022)
            canvas.press(.gateRed, 1.5, box(x, y, h), grain: 0.1)
        }
    }

    // MARK: - Things people make

    private func paintCairn(_ count: Int, x: Double, y: Double, height h: Double, _ r: EmakiRandom) {
        let shown = max(3, min(5, count)), sizes = (0..<shown).map { 1 - Double($0) * 0.17 }, all = sizes.reduce(0, +)
        var foot = y
        for size in sizes {
            let tall = h * size / all, wide = tall * (1.75 + r() * 0.5) + h * 0.12 * size, middle = x + (r() - 0.5) * h * 0.08
            let stone = CGPath(
                roundedRect: CGRect(x: middle - wide / 2, y: foot - tall, width: wide, height: tall * 1.04), cornerWidth: min(wide, tall) * 0.46,
                cornerHeight: tall * 0.46, transform: nil)
            paintSolid(stone, .slate.blended(.sumi, 0.35), 0.75 + r() * 0.3, edge: max(1.2, h * 0.014), box(x, y, h))
            foot -= tall * 0.94
        }
    }

    /// Two walkers' staffs, leaning on each other.
    private func paintStaffs(x: Double, y: Double, height h: Double) {
        let staffs = [(-0.24, 0.1), (0.24, -0.1)].map { (CGPoint(x + $0.0 * h, y), CGPoint(x + $0.1 * h, y - h)) }
        func sticks(_ width: Double) { for (foot, head) in staffs { taper([foot, head], from: h * width, to: h * width) } }
        brush.setAlpha(1)
        sticks(0.075)
        canvas.wipe(canvas.paper, 0.95, box(x, y, h))
        brush.setAlpha(1)
        sticks(0.055)
        canvas.press(.rust.blended(.sumi, 0.45), 1.25, box(x, y, h), grain: 0.3)
        // The red cloth each is held by.
        brush.setAlpha(1)
        for (foot, head) in staffs {
            func along(_ share: Double) -> CGPoint { CGPoint(EmakiMath.mix(foot.x, head.x, share), EmakiMath.mix(foot.y, head.y, share)) }
            taper([along(0.76), along(0.92)], from: h * 0.085, to: h * 0.085)
        }
        canvas.press(.gateRed, 1.3, box(x, y, h), grain: 0.2)
    }

    private func paintStoneLantern(x: Double, y: Double, height h: Double) {
        let box = box(x, y, h * 1.6), stone = CGMutablePath()
        stone.addRect(CGRect(x: x - h * 0.2, y: y - h * 0.1, width: h * 0.4, height: h * 0.1))
        stone.addRect(CGRect(x: x - h * 0.07, y: y - h * 0.5, width: h * 0.14, height: h * 0.42))
        stone.addRect(CGRect(x: x - h * 0.18, y: y - h * 0.8, width: h * 0.36, height: h * 0.32))
        stone.move(to: CGPoint(x - h * 0.34, y - h * 0.76))
        stone.addQuadCurve(to: CGPoint(x, y - h * 1.02), control: CGPoint(x - h * 0.1, y - h * 0.84))
        stone.addQuadCurve(to: CGPoint(x + h * 0.34, y - h * 0.76), control: CGPoint(x + h * 0.1, y - h * 0.84))
        stone.closeSubpath()
        paintSolid(stone, .slate.blended(.sumi, 0.3), 0.9, edge: max(1.2, h * 0.02), box)
        paintLantern(x: x, y: y - h * 0.64, radius: h * 0.2)
    }

    /// A low roof, a lit window and smoke, at the end of the longest day.
    private func paintTeahouse(x: Double, y: Double, height h: Double, _ r: EmakiRandom) {
        let box = box(x, y, h * 1.5)
        func at(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x + u * h, y - v * h) }
        func rect(_ u: Double, _ v: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: x + u * h, y: y - (v + height) * h, width: width * h, height: height * h)
        }
        paintSolid(CGPath(rect: rect(-0.52, 0, 1.04, 0.5), transform: nil), .rust.blended(.sumi, 0.35), 0.45, edge: h * 0.014, box)
        brush.setAlpha(1)
        for left in [-0.4, -0.02] { brush.fill(rect(left, 0.1, 0.32, 0.31)) }
        canvas.wipe(EmakiPigment(1, 0.84, 0.52), 1, box)
        for u in [-0.52, -0.4, -0.24, -0.08, -0.02, 0.14, 0.3, 0.52] { taper([at(u, 0), at(u, 0.5)], from: h * 0.022, to: h * 0.022) }
        taper([at(-0.4, 0.26), at(0.3, 0.26)], from: h * 0.014, to: h * 0.014)
        taper([at(-0.62, 0.01), at(0.62, 0.01)], from: h * 0.05, to: h * 0.05)
        canvas.press(.sumi.blended(.rust, 0.35), 1.2, box, grain: 0.2)
        let roof = CGMutablePath()
        roof.move(to: at(-0.8, 0.46))
        roof.addQuadCurve(to: at(-0.34, 0.86), control: at(-0.5, 0.56))
        roof.addLine(to: at(0.34, 0.86))
        roof.addQuadCurve(to: at(0.8, 0.46), control: at(0.5, 0.56))
        roof.addQuadCurve(to: at(-0.8, 0.46), control: at(0, 0.4))
        roof.closeSubpath()
        paintSolid(roof, .sumi.blended(.slate, 0.5), 1.15, edge: h * 0.02, box)
        // Smoke that rises, bends and thins.
        for strand in 0..<3 {
            let start = at(0.2 + Double(strand) * 0.03, 0.88), sway = (r() - 0.5) * 0.12
            let line = curve(start, at(0.42 + sway, 1.05), at(0.24 + sway, 1.2)) + curve(at(0.24 + sway, 1.2), at(0.1, 1.32), at(0.34 + sway, 1.44)).dropFirst()
            brush.setAlpha(0.22)
            taper(line, from: h * 0.03, to: h * 0.1)
        }
        canvas.press(.slate, 0.55, box, grain: 0.5)
    }
}
