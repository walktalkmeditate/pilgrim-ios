import UIKit

/// Rings on water, and dots at the edge of the page for the water that is too far away to be seen. Each goes by itself.
@MainActor
final class InkAnswers {
    /// On the land, and beside it.
    let rings = UIView(), edge = UIView()
    private var color = UIColor.black

    init() {
        for view in [rings, edge] {
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }
    }

    func dress(_ paper: InkPaper) { color = paper == .light ? UIColor(red: 0.16, green: 0.33, blue: 0.45, alpha: 1) : InkColors.ink(paper) }

    /// `size` is that of the water.
    func ring(at middle: CGPoint, size: CGSize) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (delay, shift, color) in [(0.0, 0.0, UIColor.white), (0, 1.2, color), (0.42, 0, .white), (0.42, 1.2, color)] {
            let small = CGRect(x: middle.x - 3, y: middle.y - 1.5 + shift, width: 6, height: 3)
            let large = CGRect(x: middle.x - size.width * 0.58, y: middle.y - size.height * 0.62 + shift, width: size.width * 1.16, height: size.height * 1.24)
            spread(in: rings, from: small, to: large, color: color, seconds: 1.6, after: delay)
        }
    }

    /// `y` on the screen. It stays for as long as somebody may be looking for it.
    func dot(at y: CGFloat, isFirst: Bool) {
        let radius: CGFloat = isFirst ? 4.2 : 3, middle = CGPoint(x: edge.bounds.width - 11, y: y), dot = CAShapeLayer()
        dot.path = UIBezierPath(ovalIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)).cgPath
        dot.fillColor = color.cgColor
        edge.layer.addSublayer(dot)
        let stay = CAKeyframeAnimation(keyPath: "opacity")
        (stay.values, stay.keyTimes, stay.duration) = ([0, 0.85, 0.85, 0], [0, 0.04, 0.8, 1], 6)
        run(stay, on: dot, until: 6)
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let near = CGRect(x: middle.x - 3, y: middle.y - 3, width: 6, height: 6)
        spread(in: edge, from: near, to: near.insetBy(dx: -13, dy: -13), color: color, seconds: 1.3, after: 0)
    }

    private func spread(in view: UIView, from small: CGRect, to large: CGRect, color: UIColor, seconds: Double, after delay: Double) {
        let ring = CAShapeLayer(), spread = CABasicAnimation(keyPath: "path"), fade = CABasicAnimation(keyPath: "opacity"), both = CAAnimationGroup()
        (ring.fillColor, ring.strokeColor, ring.lineWidth, ring.opacity) = (nil, color.cgColor, 1.4, 0)
        (spread.fromValue, spread.toValue) = (UIBezierPath(ovalIn: small).cgPath, UIBezierPath(ovalIn: large).cgPath)
        (fade.fromValue, fade.toValue) = (0.85, 0)
        (both.animations, both.duration, both.beginTime) = ([spread, fade], seconds, CACurrentMediaTime() + delay)
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        view.layer.addSublayer(ring)
        run(both, on: ring, until: seconds + delay)
    }

    private func run(_ animation: CAAnimation, on layer: CALayer, until seconds: Double) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
        if !(animation is CAAnimationGroup) { layer.opacity = 0 }
        layer.add(animation, forKey: "answer")
        CATransaction.commit()
    }
}
