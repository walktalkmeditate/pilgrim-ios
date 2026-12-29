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

    func show(_ images: [CGImage], isStill: Bool) {
        guard images.count != shown.count || !zip(images, shown).allSatisfy({ $0 === $1 }) else { return }
        shown = images
        let before = sheets
        sheets = images.enumerated().map { number, image in
            let sheet = UIImageView(image: UIImage(cgImage: image))
            sheet.frame = place(of: number)
            sheet.alpha = 0
            addSubview(sheet)
            return sheet
        }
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

/// The one who walks. Their feet are where this view is put.
final class InkWalkerView: UIView {
    private let figure = UIImageView(), light = CAGradientLayer()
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
        guard frames.first !== self.frames.first else { return }
        self.frames = frames
        draw(min(shown, frames.count - 1))
    }

    /// `height` in points, `lantern` from 0 to 1.
    func stand(_ height: CGFloat, lantern: Double) {
        let scale = height / InkWalker.height, size = CGSize(width: InkWalker.frame.width * scale, height: InkWalker.frame.height * scale)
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
