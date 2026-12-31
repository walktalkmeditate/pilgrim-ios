import UIKit

/// The branch with the latest seal on its thread, in the corner of the painted Journal. Only the seal can be touched.
/// It moves when the land does, and its clock stops as soon as it hangs still.
final class InkBranchView: UIView {
    var onOpenSeals: () -> Void = {}
    var onAsk: () -> Void = {}
    /// Whether anything on the land moves by itself just now.
    var hasAir: () -> Bool = { false }

    private let branch = UIImageView(), shade = UIImageView(), hanger = UIView(), thread = UIView(), sealTag = InkSealTag(), lantern = InkLanternTag()
    private var sway = InkSway()
    private var lift = 0.0
    private(set) var wantedLift = 0.0
    var isMoving: Bool { clock != nil }
    private var clock: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var breezes: Timer?
    private var shown: (season: InkBranch.Season, isNight: Bool)?
    private var painting: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        branch.layer.anchorPoint = Self.anchor(of: InkBranch.root, in: InkBranch.frame)
        hanger.layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        thread.backgroundColor = UIColor(red: 0.72, green: 0.2, blue: 0.14, alpha: 1)
        lantern.layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        [hanger, lantern, branch].forEach(addSubview)
        (shade.alpha, shade.tintColor) = (0, UIColor(red: 0.13, green: 0.18, blue: 0.33, alpha: 1))
        branch.addSubview(shade)
        lantern.addAction(UIAction { [weak self] _ in self?.onAsk() }, for: .touchUpInside)
        [thread, sealTag].forEach(hanger.addSubview)
        sealTag.addAction(UIAction { [weak self] _ in self?.onOpenSeals() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        [lantern, sealTag].first { $0.point(inside: $0.convert(point, from: self), with: event) }
    }

    private static func anchor(of point: CGPoint, in box: EmakiCanvas.Box) -> CGPoint {
        CGPoint(x: (point.x - box.x0) / (box.x1 - box.x0), y: (point.y - box.y0) / (box.y1 - box.y0))
    }

    // MARK: - What it shows

    func dress(for season: InkBranch.Season, isNight: Bool) {
        guard shown.map({ $0.season != season || $0.isNight != isNight }) ?? true else { return }
        shown = (season, isNight)
        painting?.cancel()
        painting = Task { [weak self] in
            // One after the other, because each needs a whole canvas or two.
            let (painted, tag) = await Task.detached(priority: .userInitiated) {
                (InkBranch.paint(season, isNight: isNight), InkBranch.paintTag(isNight: isNight))
            }.value
            guard let self, !Task.isCancelled else { return }
            branch.image = painted.map { UIImage(cgImage: $0) }
            shade.image = branch.image?.withRenderingMode(.alwaysTemplate)
            sealTag.wood = tag.map { UIImage(cgImage: $0) }
        }
    }

    func hang(_ walk: Walk?) { sealTag.hang(walk) }

    /// Dusk falls on it, too, and the lantern is lit.
    func light(_ isLit: Bool) {
        lantern.light(isLit)
        UIView.animate(withDuration: 1.5, delay: 0, options: .beginFromCurrentState) {
            self.shade.alpha = isLit ? 0.55 : 0
            self.sealTag.alpha = isLit ? 0.6 : 1
        }
    }

    // MARK: - What moves it

    /// In thousandths of the page's width, positive when the land moves up.
    func push(_ distance: Double) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        sway.push(distance)
        start()
    }

    /// The land has come to rest with these words on it.
    func settle(over words: [ClosedRange<Double>]) {
        let free = InkBranch.lift(over: words)
        wantedLift = free ?? 0
        // Where no height is free the words are read through the leaves.
        UIView.animate(withDuration: 0.4) { self.branch.alpha = free == nil ? 0.3 : 1 }
        if UIAccessibility.isReduceMotionEnabled {
            lift = wantedLift
            place()
        } else {
            start()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        breezes?.invalidate()
        breezes = nil
        guard window != nil else { return stop() }
        // Goes on from where it was when it left.
        start()
        breezes = Timer.scheduledTimer(withTimeInterval: 14, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // On Path it is out of sight.
                if self?.isHidden == false { self?.breeze() }
            }
        }
        breezes?.tolerance = 4
    }

    func breeze() {
        guard hasAir(), !UIAccessibility.isReduceMotionEnabled, clock == nil else { return }
        sway.breeze()
        start()
    }

    // MARK: - The clock

    private func start() {
        guard clock == nil, window != nil else { return }
        lastFrame = 0
        // The link holds its target, and the target must not hold the view.
        clock = CADisplayLink(target: InkClock { [weak self] in self?.step($0) }, selector: #selector(InkClock.tick))
        clock?.add(to: .main, forMode: .common)
    }

    private func stop() {
        clock?.invalidate()
        clock = nil
    }

    private func step(_ link: CADisplayLink) {
        let seconds = lastFrame == 0 ? link.duration : link.timestamp - lastFrame
        lastFrame = link.timestamp
        sway.step(seconds)
        lift += (wantedLift - lift) * (1 - exp(-min(seconds, 0.1) * 3.5))
        if abs(wantedLift - lift) < 0.3 { lift = wantedLift }
        place()
        if sway.isStill && lift == wantedLift { stop() }
    }

    // MARK: - Where it hangs

    override func layoutSubviews() {
        super.layoutSubviews()
        place()
    }

    private func place() {
        let unit = bounds.width / EmakiCanvas.w
        guard unit > 0 else { return }
        func y(_ page: Double) -> Double { bounds.height - (EmakiCanvas.h - page) * unit }
        let root = CGPoint(x: InkBranch.root.x * unit, y: y(InkBranch.root.y - lift)), box = InkBranch.frame
        branch.bounds = CGRect(x: 0, y: 0, width: (box.x1 - box.x0) * unit, height: (box.y1 - box.y0) * unit)
        branch.center = root
        branch.transform = CGAffineTransform(rotationAngle: sway.bend)
        // The thread is as much longer as the branch is higher, so the seal stays under the same thumb.
        let arm = CGPoint(x: InkBranch.knot.x - InkBranch.root.x, y: InkBranch.knot.y - InkBranch.root.y)
            .applying(CGAffineTransform(rotationAngle: sway.bend))
        let radius = InkBranch.tagRadius * unit, length = (InkBranch.tag.y - InkBranch.knot.y + lift) * unit
        hanger.transform = .identity
        hanger.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: length + radius)
        hanger.layer.position = CGPoint(x: root.x + arm.x * unit, y: root.y + arm.y * unit)
        shade.frame = branch.bounds
        let far = CGPoint(x: InkBranch.lanternKnot.x - InkBranch.root.x, y: InkBranch.lanternKnot.y - InkBranch.root.y)
            .applying(CGAffineTransform(rotationAngle: sway.bend))
        lantern.transform = .identity
        lantern.place(unit, thread: InkBranch.lanternThread + lift)
        lantern.layer.position = CGPoint(x: root.x + far.x * unit, y: root.y + far.y * unit)
        lantern.transform = CGAffineTransform(rotationAngle: sway.swing * 0.8)
        thread.frame = CGRect(x: radius - 2 * unit, y: 0, width: 4 * unit, height: length - radius + 10 * unit)
        sealTag.frame = CGRect(x: 0, y: length - radius, width: radius * 2, height: radius * 2)
        hanger.transform = CGAffineTransform(rotationAngle: sway.swing)
    }
}

/// The paper lantern. Lit, it makes dusk on the land, and touched again it is day.
private final class InkLanternTag: UIControl {
    private let thread = UIView(), paper = UIImageView(), glow = CAGradientLayer()
    private var pictures: [Bool: UIImage] = [:], isLit = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        glow.type = .radial
        glow.colors = [(0.7, 0.0), (0.25, 0.4), (0.0, 1.0)].map { UIColor(red: 1, green: 0.8, blue: 0.42, alpha: $0.0).cgColor }
        (glow.locations, glow.startPoint, glow.endPoint, glow.opacity) = ([0, 0.4, 1], CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1), 0)
        layer.addSublayer(glow)
        thread.backgroundColor = UIColor(red: 0.2, green: 0.17, blue: 0.15, alpha: 1)
        for view in [thread, paper] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "ink_lantern"
        name()
        Task { [weak self] in
            let (day, night) = await Task.detached(priority: .userInitiated) { (InkHangingLantern.paint(isLit: false), InkHangingLantern.paint(isLit: true)) }.value
            guard let self else { return }
            pictures = [false: day, true: night].compactMapValues { $0.map { UIImage(cgImage: $0) } }
            paper.image = pictures[isLit]
        }
    }

    required init?(coder: NSCoder) { nil }

    private func name() {
        accessibilityLabel = isLit ? "Lantern, lit" : "Lantern"
        accessibilityHint = isLit ? "Makes it day again" : "Asks the land for a word from your walks"
    }

    func light(_ isLit: Bool) {
        self.isLit = isLit
        name()
        UIView.transition(with: paper, duration: 0.9, options: .transitionCrossDissolve) { self.paper.image = self.pictures[isLit] }
        glow.opacity = isLit ? 1 : 0
    }

    /// `unit` is one thousandth of the page's width.
    func place(_ unit: CGFloat, thread length: CGFloat) {
        let size = CGSize(width: InkHangingLantern.frame.width * unit, height: InkHangingLantern.frame.height * unit), above = max(0, length) * unit
        bounds = CGRect(x: 0, y: 0, width: size.width, height: above + size.height)
        thread.frame = CGRect(x: size.width / 2 - 1.2 * unit, y: 0, width: 2.4 * unit, height: above + 2)
        paper.frame = CGRect(origin: CGPoint(x: 0, y: above), size: size)
        let reach = 150 * unit
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = CGRect(x: size.width / 2 - reach, y: above + size.height * 0.55 - reach, width: reach * 2, height: reach * 2)
        CATransaction.commit()
    }

    /// A finger needs more than a small lantern.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let paper = paper.frame, short = max(0, 44 - paper.width) / 2
        return paper.insetBy(dx: -short, dy: -max(0, 44 - paper.height) / 2).contains(point)
    }
}

/// Lets a display link call something without keeping it.
private final class InkClock: NSObject {
    private let onTick: (CADisplayLink) -> Void
    init(_ onTick: @escaping (CADisplayLink) -> Void) { self.onTick = onTick }
    @objc func tick(_ link: CADisplayLink) { onTick(link) }
}

/// The round of wood with the seal of the latest walk. A new seal turns it over.
private final class InkSealTag: UIControl {
    private let face = UIView(), back = UIImageView(), print = UIImageView()
    private var walk: UUID?
    private var printing: Task<Void, Never>?
    var wood: UIImage? { didSet { back.image = wood } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        face.isUserInteractionEnabled = false
        addSubview(face)
        [back, print].forEach(face.addSubview)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Goshuin seal book"
        accessibilityHint = "Opens your collection of walk seals"
        accessibilityIdentifier = "goshuin_fab"
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        face.frame = bounds
        // The painting of the wood has room around it for its shadow.
        let reach = bounds.width * (InkBranch.tagFrame.x1 - InkBranch.tagFrame.x0) / (InkBranch.tagRadius * 2)
        back.frame = CGRect(x: (bounds.width - reach) / 2, y: (bounds.height - reach) / 2, width: reach, height: reach)
        print.frame = bounds.insetBy(dx: bounds.width * 0.055, dy: bounds.height * 0.055)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.insetBy(dx: -6, dy: -6).contains(point) }

    func hang(_ latest: Walk?) {
        guard latest?.uuid != walk else { return }
        let isNew = walk != nil && latest != nil
        walk = latest?.uuid
        printing?.cancel()
        printing = Task { [weak self] in
            var image: UIImage?
            if let latest { image = await InkSealPrint.image(of: latest) }
            guard let self, !Task.isCancelled else { return }
            guard isNew, window != nil, !UIAccessibility.isReduceMotionEnabled else { return print.image = image }
            UIView.transition(with: face, duration: 0.9, options: [.transitionFlipFromRight, .curveEaseInOut]) { self.print.image = image }
        }
    }
}

/// A seal as it comes out on wood: in vermilion, with its fine lines thick enough to be read this small.
enum InkSealPrint {
    /// A seal is kept once it was drawn. One that never was needs the whole route, and a walk can be read on the main thread only,
    /// so that waits until nothing on screen moves.
    @MainActor
    static func image(of walk: Walk, onDark: Bool = false) async -> UIImage? {
        let id = walk.uuid?.uuidString
        var seal = await Task.detached(priority: .userInitiated) { id.flatMap(SealCache.shared.seal) }.value
        if seal == nil {
            try? await Task.sleep(for: .milliseconds(600))
            if Task.isCancelled { return nil }
            let input = SealInput(walk: walk)
            seal = await Task.detached(priority: .utility) { SealGenerator.generate(from: input) }.value
        }
        guard let seal else { return nil }
        return await Task.detached(priority: .utility) { image(of: seal, onDark: onDark) }.value
    }

    static func image(of seal: UIImage, onDark: Bool = false) -> UIImage {
        let size = CGSize(width: 72, height: 72), format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let ink = seal.withTintColor(onDark ? UIColor(red: 0.93, green: 0.45, blue: 0.36, alpha: 1) : UIColor(red: 0.62, green: 0.16, blue: 0.1, alpha: 1))
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for (x, y) in [(0, 0), (0.4, 0), (-0.4, 0), (0, 0.4), (0, -0.4)] {
                ink.draw(in: CGRect(origin: CGPoint(x: x, y: y), size: size), blendMode: .normal, alpha: 1)
            }
        }
    }
}
