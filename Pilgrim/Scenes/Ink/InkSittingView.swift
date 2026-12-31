import SwiftUI

/// The place to sit, behind the time and the rest of the screen.
struct InkSittingStage: View {
    let place: InkSittingPlace
    let breath: InkBreath
    /// How many five minutes have gone by.
    let fallen: Int
    /// The moon grows a little darker while the guide speaks.
    let isListening: Bool
    let isClosing: Bool
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill

    private struct Sheet: Equatable { let paper: InkPaper, tall: Double }

    var body: some View {
        let paper = InkPaper(appearance, scheme)
        GeometryReader { screen in
            let sheet = Sheet(paper: paper, tall: Self.tall(screen.size))
            InkSittingCanvas(
                place: place, sitting: place.sitting, image: place.image, moon: place.moon, breath: breath, fallen: fallen, isListening: isListening,
                isClosing: isClosing, isStill: isStill)
                .task(id: sheet) { if screen.size.width > 0 { await place.open(on: sheet.paper, tall: sheet.tall) } }
        }
        .background(Color(uiColor: InkColors.paper(paper)))
        .ignoresSafeArea()
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await place.look()
            }
        }
    }

    /// Where the words begin, as a share of the screen's height.
    static func words(in size: CGSize) -> Double { InkSitting.words(tall(size)) / max(1, tall(size)) }

    static func tall(_ size: CGSize) -> Double { size.width > 0 ? (size.height / size.width * EmakiCanvas.w).rounded() : 0 }
}

private struct InkSittingCanvas: UIViewRepresentable {
    let place: InkSittingPlace
    let sitting: InkSitting?
    let image, moon: CGImage?
    let breath: InkBreath
    let fallen: Int
    let isListening, isClosing, isStill: Bool

    func makeUIView(context: Context) -> InkSittingView { InkSittingView() }

    func updateUIView(_ view: InkSittingView, context: Context) {
        (view.breath, view.isListening, view.isStill) = (breath, isListening, isStill)
        view.show(sitting, image, walker: place.walker, moon: moon)
        view.fallen = fallen
        if isClosing { view.close() }
    }

    static func dismantleUIView(_ view: InkSittingView, coordinator: ()) { view.stop() }
}

/// The painting, and the few things on it that move: the moon in strips, one ring, and what comes down every five minutes. The
/// number of layers is the same after a minute and after an hour.
final class InkSittingView: UIView {
    var breath = InkBreath.still
    var isListening = false
    var isStill = false
    var fallen = 0 {
        didSet { if fallen > oldValue, !isStill { drop() } }
    }

    private let land = CALayer(), water = CALayer(), moon = CALayer(), ring = CAShapeLayer(), splash = CAShapeLayer(), walker = CALayer(), falling = CALayer()
    private var strips: [CALayer] = []
    private var sitting: InkSitting?
    private var link: CADisplayLink?
    private let began = CACurrentMediaTime()
    private var closed: Double?, dropped: (at: Double, number: Int)?
    private var voice = 0.0, before = 0.0

    private var scale: CGFloat { bounds.width / EmakiCanvas.w }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        [land, water, walker, falling].forEach(layer.addSublayer)
        [ring, splash, moon].forEach(water.addSublayer)
        for shape in [ring, splash] {
            shape.fillColor = nil
            shape.strokeColor = UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1).cgColor
            shape.lineWidth = 1.3
            shape.opacity = 0
        }
        strips = (0..<InkSettling.strips).map { _ in CALayer() }
        strips.forEach(moon.addSublayer)
        falling.opacity = 0
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - The clock

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop() } else { start() }
    }

    private func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: Beat(self), selector: #selector(Beat.pass(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    /// The link holds on to its target for good, so it must not be the view.
    private final class Beat {
        weak var view: InkSittingView?
        init(_ view: InkSittingView) { self.view = view }

        @objc func pass(_ link: CADisplayLink) {
            guard let view else { return link.invalidate() }
            view.draw(at: CACurrentMediaTime())
        }
    }

    // MARK: - The painting

    func show(_ sitting: InkSitting?, _ image: CGImage?, walker figure: CGImage?, moon picture: CGImage?) {
        if let picture, strips.first?.contents == nil {
            for (index, strip) in strips.enumerated() {
                strip.contents = picture
                strip.contentsRect = CGRect(x: 0, y: CGFloat(index) / CGFloat(strips.count), width: 1, height: 1 / CGFloat(strips.count))
            }
        }
        if sitting != self.sitting {
            self.sitting = sitting
            setNeedsLayout()
        }
        let shown = land.contents.map { $0 as AnyObject }
        guard shown !== image.map({ $0 as AnyObject }) else { return }
        // The first one comes out of the paper, and with the evening one goes over into the next so slowly that nobody sees it.
        let fade = CATransition()
        (fade.type, fade.duration) = (.fade, shown == nil || image == nil ? 1.2 : InkSittingPlace.fading)
        land.add(fade, forKey: "light")
        walker.add(fade, forKey: "light")
        (land.contents, walker.contents) = (image, image == nil ? nil : figure)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        land.frame = bounds
        water.frame = bounds
        guard let sitting else { return }
        let mask = CAShapeLayer(), shore = CGMutablePath()
        shore.addLines(between: sitting.shore.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
        shore.closeSubpath()
        mask.path = shore
        water.mask = mask
        let k = sitting.moon.radius / InkPainter.reflected.radius * scale, size = CGSize(width: InkPainter.reflected.width * k, height: InkPainter.reflected.height * k)
        moon.bounds.size = size
        moon.anchorPoint = CGPoint(x: 0.5, y: InkPainter.reflected.middle / InkPainter.reflected.height)
        moon.position = CGPoint(x: sitting.moon.x * scale, y: sitting.moon.y * scale)
        for (index, strip) in strips.enumerated() {
            strip.bounds.size = CGSize(width: size.width, height: size.height / CGFloat(strips.count))
            strip.position = CGPoint(x: size.width / 2, y: size.height * (CGFloat(index) + 0.5) / CGFloat(strips.count))
        }
        let figure = scale * 0.92
        walker.frame = CGRect(
            x: sitting.seat.x * scale - InkWalker.feet.x * figure, y: sitting.seat.y * scale - InkWalker.feet.y * figure,
            width: InkWalker.frame.width * figure, height: InkWalker.frame.height * figure)
    }

    // MARK: - What moves

    func close() { if closed == nil { closed = CACurrentMediaTime() } }

    private func drop() {
        guard let sitting, closed == nil else { return }
        dropped = (CACurrentMediaTime(), fallen)
        let kind = InkFall.kind(on: sitting.dayOfYear), picture = InkLifeView.picture(of: kind, isDark: sitting.land.isDarkBelow)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        falling.contents = picture.cgImage
        falling.bounds.size = CGSize(width: picture.size.width * 1.7, height: picture.size.height * 1.7)
        CATransaction.commit()
    }

    func draw(at time: Double) {
        guard let sitting, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let passed = before == 0 ? 0 : min(0.2, time - before), gone = closed.map { EmakiMath.clamp((time - $0) / 2) } ?? 0
        before = time
        voice = EmakiMath.clamp(voice + (isListening ? passed : -passed) / 2)
        let open = breath.open(at: time), unrest = isStill ? 0 : InkSettling.unrest(after: time - began)
        let wide = isStill ? 0.84 : (0.56 + 0.44 * open) * (1 - 0.6 * gone)
        moon.setAffineTransform(CGAffineTransform(scaleX: wide, y: isStill ? wide : 0.62 * wide / 0.84 + 0.38 * wide * wide))
        moon.opacity = Float((isStill ? 0.3 + 0.65 * open : 0.62 + 0.34 * open) * (1 - 0.35 * voice) * (1 - gone))
        for (index, strip) in strips.enumerated() {
            strip.setAffineTransform(CGAffineTransform(translationX: InkSettling.shift(index, at: time, unrest: unrest) * 2 * sitting.moon.radius * scale, y: 0))
        }
        spread(ring, from: (sitting.moon.x, sitting.moon.y + sitting.moon.radius * 0.2), to: 560, isStill || closed != nil ? nil : breath.ring(at: time))
        guard let dropped else { return }
        let age = time - dropped.at, fall = InkFall.at(age, number: dropped.number), place = (x: sitting.moon.x - sitting.moon.radius * 1.5, y: sitting.moon.y + 20)
        falling.position = CGPoint(x: (place.x + fall.aside) * scale, y: (place.y + fall.up) * scale)
        falling.setAffineTransform(CGAffineTransform(rotationAngle: fall.turn))
        falling.opacity = Float(fall.alpha * (1 - gone))
        let since = (age - InkFall.falls) / 3.2
        spread(splash, from: place, to: 150, (0..<1).contains(since) ? (1 - (1 - since) * (1 - since), 1 - since) : nil)
        if age > InkFall.lasts { self.dropped = nil }
    }

    private func spread(_ shape: CAShapeLayer, from middle: (x: Double, y: Double), to reach: Double, _ ring: (reach: Double, alpha: Double)?) {
        guard let ring else { return shape.opacity = 0 }
        let wide = (16 + reach * ring.reach) * scale
        shape.path = CGPath(ellipseIn: CGRect(x: middle.x * scale - wide, y: middle.y * scale - wide * 0.42, width: wide * 2, height: wide * 0.84), transform: nil)
        shape.opacity = Float(ring.alpha * 0.75)
    }
}
