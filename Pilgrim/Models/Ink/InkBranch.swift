import CoreGraphics
import Foundation

/// The branch that leans in beside the Journal, with the latest seal on a thread. Measured on a page 1000 wide whose lower edge
/// is the lower edge of the screen.
enum InkBranch {
    enum Season: CaseIterable {
        case winter, spring, summer, autumn

        init(on date: Date, isSouthern: Bool) {
            // Other calendars begin their years elsewhere.
            let month = Calendar(identifier: .gregorian).component(.month, from: date)
            self = Self.allCases[((month + (isSouthern ? 6 : 0)) % 12) / 3]
        }
    }

    /// What is painted. It reaches beyond the edge of the screen, so that no end shows when it bends.
    static let frame = EmakiCanvas.Box(x0: 640, y0: 900, x1: 1060, y1: 1250)
    /// Where it grows from, and where the thread is tied.
    static let root = CGPoint(1030, 1052), knot = CGPoint(885, 1100)
    static let tag = CGPoint(886, 1330), tagRadius = 76.0
    /// How high above the lower edge the leaves are, and how far in they reach.
    static let leaves = 290.0...540.0, reach = 690.0
    private static let mostLift = 250.0, mostDip = 60.0, air = 10.0

    /// How far the branch must rise to leave these words free, less than nothing when it must dip, or nil when neither helps.
    static func lift(over words: [ClosedRange<Double>]) -> Double? {
        stride(from: 0, through: mostLift, by: 5).lazy.flatMap { [$0, -$0] }.filter { $0 >= -mostDip }.first { lift in
            let covered = leaves.lowerBound + lift - air...leaves.upperBound + lift + air
            return !words.contains { $0.overlaps(covered) }
        }
    }

    // MARK: - Painting

    /// With nothing behind it. Slow enough that callers must stay off the main thread.
    static func paint(_ season: Season, isNight: Bool) -> CGImage? {
        cutOut(frame, light: isNight ? 0.86 : 1) { InkBranchBrush($0).paint(season) }
    }

    /// The round of wood, before a seal is printed on it.
    static func paintTag(isNight: Bool) -> CGImage? {
        cutOut(tagFrame, light: isNight ? 0.86 : 1) { InkBranchBrush($0).paintTag() }
    }

    static let tagFrame = EmakiCanvas.Box(x0: tag.x - 96, y0: tag.y - 96, x1: tag.x + 96, y1: tag.y + 96)
    /// The canvas ends at 1000, and the branch does not.
    fileprivate static let shift = 60.0

    /// Painted once on white and once on black. Where the two agree the paint is thick, and where they differ the land shows through.
    private static func cutOut(_ box: EmakiCanvas.Box, light: Double, _ paint: (EmakiStage) -> Void) -> CGImage? {
        let width = Int(box.x1 - box.x0), height = Int(box.y1 - box.y0), left = Int(box.x0 - shift), top = Int(box.y0)
        /// Only this part is kept, so that there is never more than one whole canvas.
        func painted(on color: EmakiPigment) -> [Float]? {
            guard let stage = InkPainter.stage() else { return nil }
            stage.canvas.fill(color)
            paint(stage)
            return (0..<height).flatMap { row in
                Array(UnsafeBufferPointer(start: stage.canvas.pixels + ((row + top) * EmakiCanvas.width + left) * 3, count: width * 3))
            }
        }
        guard let onWhite = painted(on: EmakiPigment(1, 1, 1)), let onBlack = painted(on: EmakiPigment(0, 0, 0)) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            for column in 0..<width {
                let from = (row * width + column) * 3, to = (row * width + column) * 4
                let through = (0..<3).reduce(0.0) { $0 + Double(onWhite[from + $1] - onBlack[from + $1]) } / 3
                for channel in 0..<3 { bytes[to + channel] = UInt8(255 * EmakiMath.clamp(Double(onBlack[from + channel]) * light)) }
                bytes[to + 3] = UInt8(255 * EmakiMath.clamp(1 - through))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Thin ink would let the land's own colors through and turn dark on them, so most of this is painted thick.
private final class InkBranchBrush {
    private let stage: EmakiStage
    private let canvas: EmakiCanvas
    private let r = EmakiRandom(41)

    init(_ stage: EmakiStage) {
        self.stage = stage
        canvas = stage.canvas
    }

    func paint(_ season: InkBranch.Season) {
        // The painting lies a little to the left on its canvas.
        canvas.brush.saveGState()
        canvas.brush.translateBy(x: -InkBranch.shift, y: 0)
        defer { canvas.brush.restoreGState() }
        let (wood, twigs) = paintWood()
        let leafy = twigs.flatMap { twig in twig.indices.filter { Double($0) > Double(twig.count) * 0.35 && $0 % 2 == 1 }.map { twig[$0] } }
        let spots = leafy + stride(from: 16, to: wood.count, by: 3).map { wood[$0] }
        switch season {
        case .winter: paintSnowyPine(spots, wood, twigs)
        case .spring: spots.forEach(paintBlossom)
        case .summer: paintMaple(spots, [.moss, .moss.blended(.matsu, 0.5), .moss.blended(.ochre, 0.4)])
        case .autumn: paintMaple(spots, [EmakiPigment(0.16, 1.05, 1.35), EmakiPigment(0.12, 0.72, 1.3), EmakiPigment(0.26, 1.2, 1.3)])
        }
    }

    private func paintWood() -> (wood: [CGPoint], twigs: [[CGPoint]]) {
        let wood = stage.curve(CGPoint(1030, 1052), CGPoint(955, 1062), CGPoint(893, 1100), steps: 14)
            + stage.curve(CGPoint(893, 1100), CGPoint(835, 1134), CGPoint(768, 1128), steps: 14).dropFirst()
        var twigs: [[CGPoint]] = []
        canvas.brush.setAlpha(1)
        stage.taper([CGPoint(1062, 1050)] + wood, from: 20, to: 4)
        for (at, dx, dy) in [(4, -62.0, -46.0), (9, -82, -44), (15, -80, -36), (21, -58, 30), (26, -56, -18)] {
            let a = wood[at], b = CGPoint(a.x + dx, a.y + dy)
            let twig = stage.curve(a, CGPoint((a.x + b.x) / 2 + 14, EmakiMath.mix(a.y, b.y, 0.62)), b)
            stage.taper(twig, from: 6.5, to: 1.6)
            twigs.append(twig)
            for (from, side) in [(5, 1.0), (8, -1.0)] {
                let c = twig[from], d = CGPoint(c.x + dx * 0.36 + side * 20, c.y + dy * 0.3 + side * 16)
                let end = stage.curve(c, CGPoint((c.x + d.x) / 2, c.y), d, steps: 6)
                stage.taper(end, from: 4, to: 1.2)
                twigs.append(end)
            }
        }
        canvas.wipe(EmakiPigment(0.27, 0.23, 0.2), 0.94)
        for _ in 0..<60 {
            let a = wood[Int(r() * 26)]
            canvas.brush.setAlpha(0.5)
            stage.ellipse(a.x, a.y + (r() - 0.5) * 12, 6, 1.6, turn: r())
        }
        canvas.press(.sumi, 0.9)
        return (wood, twigs)
    }

    private func box(_ x: Double, _ y: Double, _ reach: Double) -> EmakiCanvas.Box {
        EmakiCanvas.Box(x0: x - InkBranch.shift - reach, y0: y - reach, x1: x - InkBranch.shift + reach, y1: y + reach)
    }

    // MARK: - Spring

    private func paintBlossom(at spot: CGPoint) {
        guard r() < 0.8 else { return }
        let x = spot.x + (r() - 0.5) * 26, y = spot.y + (r() - 0.5) * 24, size = 13 + r() * 7, turn = r() * 6, open = 0.7 + 0.3 * r()
        let box = box(x, y, size * 1.6)
        func petals(_ size: Double, alpha: Double) {
            canvas.brush.setAlpha(alpha)
            for petal in 0..<5 {
                canvas.brush.saveGState()
                canvas.brush.translateBy(x: x, y: y)
                canvas.brush.rotate(by: turn + Double(petal) * 1.2566)
                canvas.brush.scaleBy(x: 1, y: open)
                stage.ellipse(0, -size * 0.62, size * 0.44, size * 0.56)
                canvas.brush.restoreGState()
            }
        }
        petals(size, alpha: 1)
        canvas.wipe(EmakiPigment(0.99, 0.94, 0.935), 0.97, box)
        petals(size, alpha: 0.5)
        canvas.press(.rose, 0.55, box, grain: 0.4)
        petals(size * 0.42, alpha: 0.8)
        canvas.press(.rose, 0.8, box, grain: 0.3)
        canvas.brush.setAlpha(1)
        for thread in 0..<5 {
            let angle = Double(thread) * 1.3 + turn
            stage.ellipse(x + cos(angle) * size * 0.32, y + sin(angle) * size * 0.3, 1.5, 1.5)
        }
        canvas.press(.ochre, 1.6, box, grain: 0.1)
    }

    // MARK: - Summer and autumn

    private func paintMaple(_ spots: [CGPoint], _ pigments: [EmakiPigment]) {
        for _ in 0..<2 {
            for spot in spots {
                guard r() >= 0.42 else { continue }
                let x = spot.x + (r() - 0.5) * 44, y = spot.y + (r() - 0.3) * 40, size = 17 + r() * 12, turn = 3.14 + (r() - 0.5) * 2.2
                let pigment = pigments[Int(r() * 3)], box = box(x, y, size * 1.4)
                let leaf = CGMutablePath(), place = CGAffineTransform(translationX: x, y: y).rotated(by: turn)
                for step in 0...28 {
                    let angle = -2.3 + 4.6 * Double(step) / 28, lobe = pow(abs(cos(angle * 3.35)), 1.6)
                    let out = size * (0.3 + 0.82 * lobe * (1 - abs(angle) * 0.17)), point = CGPoint(sin(angle) * out, -cos(angle) * out)
                    if step == 0 { leaf.move(to: point, transform: place) } else { leaf.addLine(to: point, transform: place) }
                }
                leaf.closeSubpath()
                for isPaper in [true, false] {
                    canvas.brush.setAlpha(0.9)
                    canvas.brush.addPath(leaf)
                    canvas.brush.fillPath()
                    if isPaper { canvas.wipe(EmakiPigment(0.95, 0.93, 0.88), 0.92, box) } else { canvas.press(pigment, 0.95, box, grain: 0.45) }
                }
            }
        }
    }

    // MARK: - Winter

    private func paintSnowyPine(_ spots: [CGPoint], _ wood: [CGPoint], _ twigs: [[CGPoint]]) {
        for spot in spots {
            for _ in 0..<46 {
                let angle = -1.57 + (r() + r() - 1) * 1.5, length = 20 + r() * 22
                canvas.brush.setAlpha(0.35 + 0.6 * r())
                stage.taper(
                    [CGPoint(spot.x + (r() - 0.5) * 12, spot.y + (r() - 0.5) * 8), CGPoint(spot.x + cos(angle) * length, spot.y + sin(angle) * length)],
                    from: 1.9, to: 0.7)
            }
        }
        canvas.wipe(EmakiPigment(0.2, 0.31, 0.25), 0.95)
        var lying: [(x: Double, y: Double, rx: Double, ry: Double, turn: Double)] = []
        for spot in spots where r() < 0.55 {
            lying.append((spot.x + (r() - 0.5) * 16, spot.y - 14 - r() * 9, 15 + r() * 9, 5 + r() * 3.5, (r() - 0.5) * 0.4))
        }
        func snow(lower: Double, alpha: Double) {
            canvas.brush.setAlpha(alpha)
            stage.taper(wood.enumerated().map { CGPoint($1.x, $1.y - EmakiMath.mix(9, 3, Double($0) / Double(wood.count)) + lower) }, from: 9, to: 4)
            for twig in twigs.enumerated().filter({ $0.offset % 3 == 0 }).map(\.element) {
                stage.taper(twig.map { CGPoint($0.x, $0.y - 3 + lower) }, from: 5, to: 2.5)
            }
            // Three soft lumps make one drift.
            for drift in lying {
                for (across, size) in [(-0.45, 0.62), (0.1, 0.9), (0.55, 0.55)] {
                    stage.ellipse(drift.x + across * drift.rx, drift.y + abs(across) * 3 + lower, drift.rx * size, drift.ry * size * 1.25, turn: drift.turn)
                }
            }
        }
        // Its own shadow first, a little lower.
        snow(lower: 2.5, alpha: 1)
        canvas.wipe(EmakiPigment(0.74, 0.8, 0.86), 0.95)
        snow(lower: 0, alpha: 1)
        canvas.wipe(EmakiPigment(0.985, 0.985, 0.98), 0.97)
    }

    // MARK: - The round of wood

    func paintTag() {
        let x = InkBranch.tag.x - InkBranch.shift, y = InkBranch.tag.y, radius = InkBranch.tagRadius
        func round(_ radius: Double, lower: Double = 0) { stage.ellipse(x, y + lower, radius, radius) }
        for ring in 0..<7 {
            canvas.brush.setAlpha(0.05)
            round(radius + 1 + Double(ring) * 2, lower: 5)
        }
        canvas.press(.sumi, 0.6, grain: 0.1)
        canvas.brush.setAlpha(1)
        round(radius)
        canvas.wipe(EmakiPigment(0.97, 0.935, 0.86), 1)
        canvas.brush.setAlpha(0.28)
        round(radius)
        canvas.press(.ochre, 0.3, grain: 1)
        canvas.brush.setAlpha(0.7)
        canvas.brush.setLineWidth(3)
        canvas.brush.strokeEllipse(in: CGRect(x: x - radius + 1.5, y: y - radius + 1.5, width: radius * 2 - 3, height: radius * 2 - 3))
        canvas.wipe(EmakiPigment(0.62, 0.45, 0.32), 0.9)
        canvas.brush.setAlpha(1)
        stage.ellipse(x, y - radius + 11, 4.5, 4.5)
        canvas.wipe(EmakiPigment(0.72, 0.2, 0.14), 1)
    }
}
