import UIKit

/// Something that ink uncovers, or takes away, with a wet rim running ahead.
final class InkSpreadView: UIView {
    /// `inside` shows the content where the ink has been, `outside` where it has not.
    enum Side { case inside, outside }

    private let content: UIView, spread: InkSpread, side: Side
    private let hole = CALayer(), rim = CALayer()
    private var ride: InkRide? { didSet { if oldValue !== ride { oldValue?.stop() } } }

    init(_ content: UIView, _ spread: InkSpread, showing side: Side, frame: CGRect) {
        (self.content, self.spread, self.side) = (content, spread, side)
        super.init(frame: frame)
        isUserInteractionEnabled = false
        content.frame = bounds
        content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(content)
        content.layer.mask = hole
        layer.addSublayer(rim)
        show(0)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        (hole.frame, rim.frame) = (bounds, bounds)
    }

    /// How far the ink has run, from 0 to 1.
    private func show(_ time: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let covered = spread.covered(at: time)
        hole.contents = picture(side == .inside ? covered : covered.map { 255 - $0 })
        rim.contents = picture(spread.rim(at: time), red: 0.16, green: 0.22, blue: 0.33)
        CATransaction.commit()
    }

    /// `isDrying` runs the ink back to where it came from.
    func run(for seconds: Double, isDrying: Bool = false, then done: @escaping () -> Void = {}) {
        show(isDrying ? 1 : 0)
        ride = InkRide(for: seconds, of: self) { [weak self] time in
            guard let self else { return }
            show(isDrying ? 1 - pow(time, 1.3) : InkSpread.eased(time))
            if time >= 1 {
                ride = nil
                done()
            }
        }
    }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        // The clock would hold on to it.
        if window == nil { ride = nil }
    }

    private func picture(_ alpha: [UInt8], red: Double = 0, green: Double = 0, blue: Double = 0) -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: alpha.count * 4)
        for (index, amount) in alpha.enumerated() where amount > 0 {
            bytes[index * 4] = UInt8(Double(amount) * red)
            bytes[index * 4 + 1] = UInt8(Double(amount) * green)
            bytes[index * 4 + 2] = UInt8(Double(amount) * blue)
            bytes[index * 4 + 3] = amount
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: spread.width, height: spread.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: spread.width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent)
    }
}

/// Ink on and off, in front of the walker. The page as it was stays on top as a picture, and the ink takes it away.
@MainActor
enum InkSwitch {
    private static weak var cover: UIView?

    /// `point` is where the finger touched, in the window. `change` happens at once, under the picture.
    static func turn(isOn: Bool, at point: CGPoint, _ change: () -> Void) {
        cover?.removeFromSuperview()
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
              let before = window.snapshotView(afterScreenUpdates: false)
        else { return change() }
        if UIAccessibility.isReduceMotionEnabled {
            cover = before
            before.isUserInteractionEnabled = false
            window.addSubview(before)
            change()
            UIView.animate(withDuration: 0.4) { before.alpha = 0 } completion: { _ in before.removeFromSuperview() }
            return
        }
        let scale = Double(InkSpread.width) / window.bounds.width
        let spread = InkSpread(from: point.x * scale, point.y * scale, height: Int(window.bounds.height * scale))
        // On, the new page comes out of the finger. Off, the ink page dries back into it.
        let view = InkSpreadView(before, spread, showing: isOn ? .outside : .inside, frame: window.bounds)
        cover = view
        window.addSubview(view)
        change()
        view.run(for: isOn ? 1.5 : 1.1, isDrying: !isOn) { [weak view] in view?.removeFromSuperview() }
    }

    /// Whoever leaves the app half way finds it done.
    static func finish() { cover?.removeFromSuperview() }
}
