import QuartzCore

/// Calls back with every picture the screen shows, from 0 to 1, until it is stopped.
@MainActor
final class InkRide: NSObject {
    private var link: CADisplayLink?
    private var start: CFTimeInterval?
    private let span: Double
    private let step: (Double) -> Void

    init(for span: Double, _ step: @escaping (Double) -> Void) {
        (self.span, self.step) = (span, step)
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// The link holds on to this until then.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let start = start ?? link.timestamp
        self.start = start
        step(min(1, (link.targetTimestamp - start) / span))
    }
}
