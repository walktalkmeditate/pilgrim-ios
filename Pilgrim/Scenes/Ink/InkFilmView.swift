import SwiftUI

/// The film of a year on the screen. A touch stops it and lets it go on, and at the end it begins again.
struct InkFilmView: UIViewRepresentable {
    let painter: InkFilmPainter
    /// With Reduce Motion it waits until somebody wants it.
    let isStill: Bool

    func makeUIView(context: Context) -> InkFilmStage { InkFilmStage(painter, isStill: isStill) }
    func updateUIView(_ stage: InkFilmStage, context: Context) { stage.use(painter) }
    static func dismantleUIView(_ stage: InkFilmStage, coordinator: ()) { stage.stop() }
}

final class InkFilmStage: UIControl {
    private var painter: InkFilmPainter
    private(set) var time = 0.0
    private(set) var clock: InkRide? { didSet { if oldValue !== clock { oldValue?.stop() } } }
    private var last = 0.0
    private let ambience = InkAmbience(), hint = UIImageView(image: UIImage(systemName: "play.fill"))
    private var isWanted: Bool

    init(_ painter: InkFilmPainter, isStill: Bool) {
        (self.painter, isWanted) = (painter, !isStill)
        super.init(frame: .zero)
        isOpaque = true
        contentMode = .redraw
        hint.tintColor = .white.withAlphaComponent(0.9)
        hint.preferredSymbolConfiguration = .init(pointSize: 34)
        hint.layer.shadowOpacity = 0.4
        hint.layer.shadowOffset = .zero
        addSubview(hint)
        addAction(UIAction { [weak self] _ in self?.toggle() }, for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityIdentifier = "ink_film"
        accessibilityTraits = [.button, .startsMediaSession]
        NotificationCenter.default.addObserver(self, selector: #selector(pause), name: UIApplication.willResignActiveNotification, object: nil)
        tell()
    }

    required init?(coder: NSCoder) { nil }

    func use(_ painter: InkFilmPainter) {
        guard painter !== self.painter else { return }
        // Another year begins at its beginning. Only other words change nothing.
        if painter.film != self.painter.film { time = 0 }
        self.painter = painter
        setNeedsDisplay()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop() } else if isWanted { play() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        hint.sizeToFit()
        hint.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    private func toggle() {
        if clock == nil {
            if time >= painter.film.seconds { time = 0 }
            play()
        } else {
            pause()
        }
    }

    private func play() {
        isWanted = true
        last = CACurrentMediaTime()
        clock = InkRide(for: .infinity, rate: Float(InkFilm.rate), of: self) { [weak self] _ in self?.step() }
        tell()
    }

    @objc private func pause() {
        clock = nil
        tell()
    }

    func stop() {
        clock = nil
        ambience.stop()
    }

    private func step() {
        let now = CACurrentMediaTime()
        time += min(0.1, now - last)
        last = now
        let moment = painter.film.at(time)
        if moment.figure > 0, moment.figure <= InkWalker.steps { ambience.moved(to: InkFilm.sound(on: moment.day)) }
        setNeedsDisplay()
        if time >= painter.film.seconds { pause() }
    }

    private func tell() {
        let isPlaying = clock != nil
        hint.isHidden = isPlaying || time > 0 && time < painter.film.seconds
        accessibilityLabel = isPlaying ? "Pause the film" : "Play the film"
    }

    override func draw(_ rect: CGRect) { painter.draw(at: min(time, painter.film.seconds), in: bounds.size) }
}
