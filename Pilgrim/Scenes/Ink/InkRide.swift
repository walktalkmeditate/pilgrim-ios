import QuartzCore

/// Calls back with every picture the screen shows, from 0 to 1, until it is stopped or its owner is gone.
@MainActor
final class InkRide: NSObject {
    private var link: CADisplayLink?
    private var start: CFTimeInterval?
    private let span: Double
    private let step: (Double) -> Void
    private weak var owner: AnyObject?

    /// `rate` is how many pictures a second are enough.
    init(for span: Double, rate: Float = 120, of owner: AnyObject, _ step: @escaping (Double) -> Void) {
        (self.span, self.step, self.owner) = (span, step, owner)
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 60), maximum: rate, preferred: rate)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// The link holds on to this until then.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard owner != nil else { return stop() }
        let start = start ?? link.timestamp
        self.start = start
        step(min(1, (link.targetTimestamp - start) / span))
    }
}
