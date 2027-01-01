import UIKit

/// Path's painting on top of the land, one sheet below the other. Another choice or another hour comes up through the one before.
final class InkPathStage: UIView {
    private var shown: [CGImage] = []
    private var sheets: [UIImageView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    /// `isAtOnce` when the app has just started, and there is nothing that it could come up through.
    func show(_ images: [CGImage], isStill: Bool, isAtOnce: Bool = false) {
        guard images.count != shown.count || !zip(images, shown).allSatisfy({ $0 === $1 }) else { return }
        shown = images
        let before = sheets
        sheets = images.enumerated().map { number, image in
            let sheet = UIImageView(image: UIImage(cgImage: image))
            sheet.frame = place(of: number)
            sheet.alpha = isAtOnce ? 1 : 0
            addSubview(sheet)
            return sheet
        }
        guard !isAtOnce else { return before.forEach { $0.removeFromSuperview() } }
        let come = sheets
        // The old one stays below until the new one covers it, or the land would shine through both.
        UIView.animate(withDuration: isStill ? 0.2 : 0.6, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]) {
            come.forEach { $0.alpha = 1 }
        } completion: { _ in before.forEach { $0.removeFromSuperview() } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (number, sheet) in sheets.enumerated() { sheet.frame = place(of: number) }
    }

    /// On whole pixels, or a hair of the land would show between two sheets.
    private func place(of number: Int) -> CGRect {
        let pixel = max(1, traitCollection.displayScale), height = bounds.width * EmakiCanvas.h / EmakiCanvas.w
        func y(_ number: Int) -> CGFloat { (CGFloat(number) * height * pixel).rounded() / pixel }
        return CGRect(x: 0, y: y(number), width: bounds.width, height: y(number + 1) - y(number))
    }
}

/// Two small lights on Path that are not in its painting, because they come and go: somebody else at the far end of the trail, and
/// a lantern on the water for a walk on this day in another year.
final class InkPathLights: UIView {
    private let far = CAGradientLayer(), flame = CALayer(), float = UIImageView(), glow = CAGradientLayer()
    private var floatMiddle = CGPoint.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for light in [glow, far] {
            light.type = .radial
            light.colors = [(0.9, 0.0), (0.4, 0.35), (0.0, 1.0)].map { UIColor(red: 1, green: 0.76, blue: 0.4, alpha: $0.0).cgColor }
            light.locations = [0, 0.35, 1]
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1, y: 1)
            light.opacity = 0
            layer.addSublayer(light)
        }
        flame.backgroundColor = UIColor(red: 1, green: 0.93, blue: 0.72, alpha: 1).cgColor
        flame.borderColor = UIColor(red: 0.86, green: 0.42, blue: 0.16, alpha: 1).cgColor
        flame.opacity = 0
        layer.addSublayer(flame)
        float.alpha = 0
        addSubview(float)
        float.layer.minificationFilter = .trilinear
    }

    required init?(coder: NSCoder) { nil }

    /// `scale` is how many points one thousandth of the page is wide.
    func show(_ today: InkToday, isSomeoneOut: Bool, lantern: CGImage?, scale: CGFloat) {
        let place = today.farthest, water = today.floating, size = 62 * scale, isDark = today.isDarkBelow
        CATransaction.begin()
        CATransaction.setAnimationDuration(1.2)
        func put(_ light: CALayer, _ x: Double, _ y: Double, _ reach: CGFloat, _ strength: Float) {
            CATransaction.setDisableActions(true)
            light.frame = CGRect(x: x * scale - reach, y: y * scale - reach, width: reach * 2, height: reach * 2)
            CATransaction.setDisableActions(false)
            light.opacity = strength
        }
        put(far, place.x, place.y, size, isSomeoneOut ? (isDark ? 0.95 : 0.8) : 0)
        put(flame, place.x, place.y, 5.5 * scale, isSomeoneOut ? 1 : 0)
        flame.cornerRadius = 5.5 * scale
        flame.borderWidth = isDark ? 0 : max(0.7, 1.6 * scale)
        put(glow, water.x, water.y - 20, 95 * scale, lantern != nil ? (isDark ? 0.7 : 0.4) : 0)
        CATransaction.commit()
        if let lantern {
            let small = scale * 0.72, frame = InkFloatingLantern.frame, line = InkFloatingLantern.waterline
            if float.image?.cgImage !== lantern { float.image = UIImage(cgImage: lantern) }
            float.bounds.size = CGSize(width: frame.width * small, height: frame.height * small)
            floatMiddle = CGPoint(x: water.x * scale + (frame.width / 2 - line.x) * small, y: water.y * scale + (frame.height / 2 - line.y) * small)
            float.center = floatMiddle
        }
        let isAfloat: CGFloat = lantern == nil ? 0 : 1
        if float.alpha != isAfloat { UIView.animate(withDuration: 1.2) { self.float.alpha = isAfloat } }
    }

    /// `strength` is 0 when nothing moves, and then both only shine.
    func live(at time: Double, scale: CGFloat, strength: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let flicker = 1 + strength * (0.12 * sin(time * 2.3) + 0.07 * sin(time * 5.1 + 1))
        far.setAffineTransform(CGAffineTransform(scaleX: flicker, y: flicker))
        glow.setAffineTransform(CGAffineTransform(scaleX: 2 - flicker, y: 2 - flicker))
        CATransaction.commit()
        float.center = CGPoint(x: floatMiddle.x + strength * 3 * scale * sin(time * 0.31), y: floatMiddle.y + strength * 2.2 * scale * sin(time * 0.9))
        float.transform = CGAffineTransform(rotationAngle: strength * 0.03 * sin(time * 0.7))
    }
}

private final class InkFigure: UIImageView {
    var onActivate: () -> Void = {}

    override func accessibilityActivate() -> Bool {
        onActivate()
        return true
    }
}

/// The one who walks. Their feet are where this view is put.
final class InkWalkerView: UIView {
    private let figure = InkFigure(), light = CAGradientLayer()
    private var frames: [CGImage] = [], shown = 0
    private var pace = 0.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        light.type = .radial
        light.colors = [(0.95, 0.0), (0.45, 0.35), (0.0, 1.0)].map { UIColor(red: 1, green: 0.8, blue: 0.45, alpha: $0.0).cgColor }
        light.locations = [0, 0.35, 1]
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 1)
        light.opacity = 0
        layer.addSublayer(light)
        addSubview(figure)
        figure.layer.minificationFilter = .trilinear
    }

    required init?(coder: NSCoder) { nil }

    func dress(_ frames: [CGImage]) {
        // Standing, they may be the same picture here and there, and only one of the two can lift a hat.
        guard frames.first !== self.frames.first || frames.count != self.frames.count else { return }
        self.frames = frames
        draw(min(shown, frames.count - 1))
    }

    /// `height` in points, `lantern` from 0 to 1.
    func stand(_ height: CGFloat, lantern: Double) {
        let scale = height / InkWalker.height, size = CGSize(width: InkWalker.frame.width * scale, height: InkWalker.frame.height * scale)
        // Around the feet, and large enough for all of them: VoiceOver finds nothing in a view without a size.
        bounds = CGRect(x: -size.height, y: -size.height, width: size.height * 2, height: size.height * 2)
        figure.bounds.size = size
        figure.center = CGPoint(x: size.width / 2 - InkWalker.feet.x * scale, y: size.height / 2 - InkWalker.feet.y * scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let reach = height * 0.55
        light.frame = CGRect(x: height * 0.28 * (isTurned ? -1 : 1) - reach, y: -height * 0.39 - reach, width: reach * 2, height: reach * 2)
        light.opacity = Float(lantern)
        CATransaction.commit()
    }

    private(set) var isTurned = false

    /// They went `distance` further, on a page 1000 wide, less than nothing on the way home.
    func walk(_ distance: Double, isTurned: Bool) {
        guard frames.count > InkWalker.steps else { return }
        turn(isTurned)
        // However fast the land goes by, nobody takes more than a step at a time.
        pace += min(abs(distance) / 15, 1)
        draw(1 + Int(pace) % InkWalker.steps)
    }

    /// They look along the way they came from Path.
    func rest() {
        turn(false)
        draw(0)
    }

    /// Standing at 0, and then further down to the ground.
    func sit(_ picture: Int) { draw(picture == 0 ? 0 : InkWalker.steps + picture) }

    /// The pictures of the greeting come after all others, and only for the Journal.
    func greet(_ picture: Int) {
        if picture > 0 { turn(false) }
        draw(picture == 0 ? 0 : InkWalker.steps + InkWalker.seats + picture)
    }

    func look(back isBack: Bool) { turn(isBack) }

    // MARK: - For VoiceOver, in the Journal only

    /// Holding means nothing there, so a double tap sends them off and stops them again.
    var onActivate: () -> Void {
        get { figure.onActivate }
        set { figure.onActivate = newValue }
    }

    func speak(_ isWanted: Bool) {
        figure.isAccessibilityElement = isWanted
        figure.accessibilityTraits = .button
        figure.accessibilityLabel = "The walker"
        figure.accessibilityHint = "Walks along the trail into the past, or stops"
        figure.accessibilityIdentifier = "ink_walker"
    }

    /// Where they are, large enough for a finger.
    var body: CGRect { figure.frame.insetBy(dx: -4, dy: 0) }

    /// The same step as somebody else, a little behind them.
    func follow(_ other: InkWalkerView, behind: Int) {
        turn(other.isTurned)
        draw((1...InkWalker.steps).contains(other.shown) ? 1 + (other.shown - 1 + behind) % InkWalker.steps : other.shown)
    }

    /// `depth` from -1 to 1.
    func breathe(_ depth: Double) { figure.layer.setAffineTransform(CGAffineTransform(scaleX: isTurned ? -1 : 1, y: 1 + 0.007 * depth)) }

    private func turn(_ isTurned: Bool) {
        guard isTurned != self.isTurned else { return }
        self.isTurned = isTurned
        figure.transform = isTurned ? CGAffineTransform(scaleX: -1, y: 1) : .identity
    }

    private func draw(_ number: Int) {
        guard frames.indices.contains(number) else { return }
        shown = number
        if figure.image?.cgImage !== frames[number] { figure.image = UIImage(cgImage: frames[number]) }
    }
}

/// A little light mist behind the clock, from the top of the screen.
final class InkClockMist: UIView {
    override static var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = [0.55, 0.42, 0].map { UIColor.white.withAlphaComponent($0).cgColor }
        gradient.locations = [0, 0.6, 1]
    }

    required init?(coder: NSCoder) { nil }
}
