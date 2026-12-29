import UIKit

/// Everything that moves on the land by itself: the air, light on the water, lanterns, and footprints. Small pictures that are
/// moved about 20 times a second, and nothing that is painted anew. It lies on the land and moves with it.
final class InkLifeView: UIView {
    struct Water { let spots: [(x: Double, y: Double)], width: Double, seed: Int }
    struct Lantern { let x, y, radius: Double }

    /// By page, in thousandths of the page's width from the top of Path.
    var waters: [Int: [Water]] = [:], lanterns: [Int: [Lantern]] = [:]
    var isDark = false { didSet { if isDark != oldValue { undress() } } }
    /// Rain falls before the sky of Path, which is dark at night on every paper.
    var isRainLight = false {
        didSet {
            guard isRainLight != oldValue else { return }
            motes.removeValue(forKey: .rain)?.forEach { $0.removeFromSuperlayer() }
        }
    }

    private var motes: [InkAir: [CALayer]] = [:], strengths: [InkAir: Double] = [:]
    private var glints: [CALayer] = [], glows: [CALayer] = [], prints: [CALayer] = [], nextPrint = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    /// `strength` goes to nothing before the clock stops, so that nobody sees the air stand still.
    func show(_ air: InkAir?, at time: Double, after seconds: Double, top: Double, height: Double, scale: CGFloat, strength: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for kind in InkAir.allCases {
            let before = strengths[kind] ?? 0, now = EmakiMath.clamp(before + seconds * (kind == air ? 1.2 : -1.2))
            guard before > 0 || now > 0 else { continue }
            strengths[kind] = now
            for (index, layer) in layers(of: kind).enumerated() {
                let mote = kind.mote(index, at: time, top: top, height: height)
                layer.position = CGPoint(x: mote.x * scale, y: mote.y * scale)
                layer.opacity = Float(mote.alpha * now * strength)
                layer.setAffineTransform(CGAffineTransform(rotationAngle: mote.turn).scaledBy(x: mote.size * scale * 2.4, y: mote.size * scale * 2.4))
            }
        }
        let seen = top - 200...top + height + 200
        let shining = waters.values.joined().filter { $0.spots.first.map { seen.contains($0.y) } ?? false }
        while glints.count < shining.count * InkGlint.count { glints.append(made(Self.glint)) }
        for (number, layer) in glints.enumerated() {
            guard number / InkGlint.count < shining.count else { layer.opacity = 0; continue }
            let water = shining[number / InkGlint.count]
            let glint = InkGlint.at(time, number: number % InkGlint.count, of: water.spots, width: water.width, seed: water.seed)
            layer.bounds.size = CGSize(width: glint.length * scale, height: 1.6)
            layer.position = CGPoint(x: glint.x * scale, y: glint.y * scale)
            layer.opacity = Float(glint.alpha * (isDark ? 0.4 : 0.85) * strength)
        }
        let lit = lanterns.values.joined().filter { seen.contains($0.y) }
        while glows.count < lit.count { glows.append(made(Self.glow)) }
        for (number, layer) in glows.enumerated() {
            guard number < lit.count else { layer.opacity = 0; continue }
            let lantern = lit[number], turn = time + Double(number) * 1.7, reach = lantern.radius * 5 * scale
            layer.bounds.size = CGSize(width: reach, height: reach)
            layer.position = CGPoint(x: lantern.x * scale, y: lantern.y * scale)
            let flicker = 0.5 + 0.22 * sin(turn * 2.1) + 0.14 * sin(turn * 3.7 + 1) + 0.08 * sin(turn * 6.1)
            layer.opacity = Float(flicker * 0.6 * strength)
        }
    }

    /// A foot was set down here in the snow, and more snow falls into it.
    func leavePrint(x: Double, y: Double, turn: Double, scale: CGFloat) {
        while prints.count < 18 { prints.append(made(Self.print)) }
        let layer = prints[nextPrint]
        nextPrint = (nextPrint + 1) % prints.count
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = CGPoint(x: x * scale, y: y * scale)
        layer.setAffineTransform(CGAffineTransform(rotationAngle: turn).scaledBy(x: scale * 2.4, y: scale * 2.4))
        CATransaction.commit()
        let filling = CABasicAnimation(keyPath: "opacity")
        (filling.fromValue, filling.toValue, filling.duration) = (isDark ? 0.5 : 0.75, 0, 5)
        filling.timingFunction = CAMediaTimingFunction(name: .easeIn)
        layer.add(filling, forKey: "filling")
    }

    func forget() { (waters, lanterns) = ([:], [:]) }

    // MARK: - The small pictures

    private func layers(of air: InkAir) -> [CALayer] {
        if let made = motes[air] { return made }
        let image = Self.picture(of: air, isDark: air == .rain ? isRainLight : isDark), layers = (0..<air.count).map { _ in made(image) }
        layers.forEach { $0.bounds.size = image.size }
        motes[air] = layers
        return layers
    }

    private func undress() {
        motes.values.joined().forEach { $0.removeFromSuperlayer() }
        motes = [:]
    }

    private func made(_ image: UIImage) -> CALayer {
        let made = CALayer()
        made.contents = image.cgImage
        made.contentsScale = image.scale
        made.bounds.size = image.size
        made.opacity = 0
        layer.addSublayer(made)
        return made
    }

    private static func drawn(_ width: Double, _ height: Double, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (3, false)
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { draw($0.cgContext) }
    }

    private static let glint = drawn(30, 2) { context in
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(x: 0, y: 0, width: 30, height: 2))
    }

    private static let print = drawn(5, 8) { context in
        context.setFillColor(UIColor(red: 0.34, green: 0.42, blue: 0.55, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: 0.6, y: 0, width: 3.6, height: 5.2))
        context.fillEllipse(in: CGRect(x: 1.2, y: 5.6, width: 2.4, height: 2.2))
    }

    private static let glow = light(UIColor(red: 1, green: 0.8, blue: 0.45, alpha: 1), size: 60)

    private static func light(_ color: UIColor, size: Double) -> UIImage {
        drawn(size, size) { context in
            let colors = [color.cgColor, color.withAlphaComponent(0.4).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1]) else { return }
            let middle = CGPoint(x: size / 2, y: size / 2)
            context.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: size / 2, options: [])
        }
    }

    private static func picture(of air: InkAir, isDark: Bool) -> UIImage {
        switch air {
        case .snow:
            light(isDark ? UIColor(white: 1, alpha: 0.95) : UIColor(red: 0.62, green: 0.71, blue: 0.82, alpha: 1), size: 9)
        case .petals:
            drawn(7, 5) { context in
                context.setFillColor((isDark ? UIColor(red: 0.62, green: 0.4, blue: 0.5, alpha: 1) : UIColor(red: 0.9, green: 0.6, blue: 0.7, alpha: 1)).cgColor)
                context.fillEllipse(in: CGRect(x: 0.5, y: 1, width: 6, height: 3.2))
            }
        case .leaves:
            drawn(9, 6) { context in
                context.setFillColor((isDark ? UIColor(red: 0.5, green: 0.2, blue: 0.14, alpha: 1) : UIColor(red: 0.77, green: 0.28, blue: 0.16, alpha: 1)).cgColor)
                context.move(to: CGPoint(x: 0.4, y: 3))
                context.addQuadCurve(to: CGPoint(x: 8.6, y: 3), control: CGPoint(x: 4, y: -0.8))
                context.addQuadCurve(to: CGPoint(x: 0.4, y: 3), control: CGPoint(x: 4, y: 6.8))
                context.fillPath()
            }
        case .rain:
            drawn(1, 30) { context in
                context.setFillColor((isDark ? UIColor(red: 0.8, green: 0.86, blue: 0.95, alpha: 1) : UIColor(red: 0.3, green: 0.4, blue: 0.48, alpha: 1)).cgColor)
                context.fillEllipse(in: CGRect(x: 0.15, y: 0, width: 0.7, height: 30))
            }
        case .fireflies:
            light(UIColor(red: 0.95, green: 0.95, blue: 0.5, alpha: 1), size: 14)
        case .dragonflies:
            drawn(16, 12) { context in
                context.setStrokeColor(UIColor(red: 0.72, green: 0.27, blue: 0.18, alpha: 1).cgColor)
                context.setLineCap(.round)
                context.setLineWidth(1.3)
                context.strokeLineSegments(between: [CGPoint(x: 1.5, y: 6), CGPoint(x: 13.5, y: 6)])
                context.setStrokeColor(UIColor(red: 0.4, green: 0.47, blue: 0.58, alpha: 0.6).cgColor)
                context.setLineWidth(1.1)
                context.strokeLineSegments(between: [
                    CGPoint(x: 10.5, y: 6), CGPoint(x: 8, y: 0.8), CGPoint(x: 10.5, y: 6), CGPoint(x: 8, y: 11.2),
                    CGPoint(x: 9, y: 6), CGPoint(x: 5, y: 1.6), CGPoint(x: 9, y: 6), CGPoint(x: 5, y: 10.4)
                ])
            }
        }
    }
}
