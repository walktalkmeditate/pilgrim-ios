import UIKit

/// Holding the walker and holding a lake, and where the land goes then. It has no clock of its own while nothing happens.
@MainActor
final class InkStroller: NSObject, UIGestureRecognizerDelegate {
    private unowned let land: InkLandController
    let hold = UILongPressGestureRecognizer()
    private(set) var greeting = InkGreeting()
    private(set) var stroll: InkStroll?
    private var from = CGPoint.zero, toldAt = 0, isTold = false
    private var isHeld = false, held: InkLand.Place?, echo: InkEcho?, others: [InkLand.Place] = [], clock: InkRide?, ride: InkRide?, last = 0.0
    /// Where the land is, finer than the screen can show it.
    private var exact = 0.0, hopped = 0.0

    let voice = InkQuietVoice()
    private let words = InkStroller.label("CormorantGaramond-SemiBold", 21, .title3), hint = InkStroller.label("CormorantGaramond-Regular", 18, .body)
    private var passed: UUID?, passing: (what: InkPassing, until: Double, isFading: Bool)?
    /// What was recorded on a walk.
    var recordings: (UUID) -> [InkVoices.Recording] = { _ in [] }
    var isAllowed: () -> Bool = { InkQuiet.isAllowed }

    init(_ land: InkLandController) {
        self.land = land
        super.init()
        hold.minimumPressDuration = InkGreeting.patience
        hold.delegate = self
        hold.addTarget(self, action: #selector(isHolding))
    }

    private static func label(_ font: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.font = UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(name: font, size: size) ?? .systemFont(ofSize: size), maximumPointSize: size * 1.9)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.alpha = 0
        label.isUserInteractionEnabled = false
        // On any part of the painting they can be read.
        label.layer.shadowOffset = .zero
        label.layer.shadowRadius = 5
        label.layer.shadowOpacity = 1
        return label
    }

    let answers = InkAnswers()

    /// `edge` is what does not move with the land.
    func lie(in ground: UIView, beside edge: UIView) {
        [answers.rings, words, hint].forEach(ground.addSubview)
        answers.edge.frame = edge.bounds
        answers.edge.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        edge.addSubview(answers.edge)
    }

    // MARK: - Holding

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let point = touch.location(in: land.scroll), isWalker = land.isWalker(at: point)
        held = isWalker ? nil : land.water(at: point)
        hold.minimumPressDuration = isWalker ? InkGreeting.patience : InkEcho.patience
        return stroll == nil && (isWalker || held != nil)
    }

    @objc private func isHolding() {
        switch hold.state {
        case .began:
            from = hold.location(in: nil)
            if let held { listen(to: held) } else { greet() }
        // Whoever slides away has thought better of it.
        case .changed where hypot(hold.location(in: nil).x - from.x, hold.location(in: nil).y - from.y) > 30:
            hold.isEnabled = false
            hold.isEnabled = true
        case .ended: if let held, echo != nil { follow(held) } else { letGo() }
        case .cancelled, .failed: rest()
        default: break
        }
    }

    // MARK: - The same water

    func listen(to place: InkLand.Place) {
        guard stroll == nil, land.isInJournal, let ground = land.land else { return }
        held = place
        others = ground.others(like: place)
        echo = InkEcho(count: others.count)
        answers.dress(land.paper)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
        last = CACurrentMediaTime()
        clock = InkRide(for: .infinity, rate: 20, of: self) { [weak self] _ in self?.sound() }
        answers.dot(at: land.edge(of: place.up), isFirst: true)
        land.ambience.drip(0)
        if others.isEmpty { show(hint, "The only walk from here", over: land.y(place.up + place.half + 16), at: place.x * land.scale) }
    }

    private func sound() {
        let now = CACurrentMediaTime(), seconds = min(0.2, now - last)
        last = now
        guard let held, let (hasRing, answering) = echo?.pass(seconds), land.calm.isSeen else { return rest() }
        if hasRing { ring(held) }
        for index in answering {
            ring(others[index])
            answers.dot(at: land.edge(of: others[index].up), isFirst: false)
        }
        if let last = answering.last { land.ambience.drip(last + 1) }
    }

    private func ring(_ place: InkLand.Place) {
        answers.ring(at: CGPoint(x: place.x * land.scale, y: land.y(place.up)), size: CGSize(width: place.width * land.scale, height: max(place.half, place.width * 0.18) * 1.7 * land.scale))
    }

    /// Let go, the land goes to the next one.
    func follow(_ place: InkLand.Place) {
        rest()
        guard let next = land.land?.next(after: place) else { return }
        land.glide(to: next.up) { [weak self] in
            self?.ring(next)
            self?.land.ambience.drip(3)
        }
    }

    private func rest() {
        (isHeld, held, echo, others) = (false, nil, nil, [])
        // The hat goes back on by the same clock.
        if greeting.amount == 0 { settle() }
        if hint.alpha > 0.5 { show(hint, nil) }
    }

    func greet() {
        guard stroll == nil, land.isInJournal else { return }
        isHeld = true
        show(hint, nil)
        guard clock == nil else { return }
        last = CACurrentMediaTime()
        clock = InkRide(for: .infinity, rate: 30, of: self) { [weak self] _ in self?.pass() }
    }

    private func pass() {
        let now = CACurrentMediaTime(), seconds = min(0.1, now - last)
        last = now
        // Whoever sits gets up first.
        if isHeld, greeting.amount == 0, !land.rise(seconds) { return }
        if greeting.pass(UIAccessibility.isReduceMotionEnabled && isHeld ? 1 : seconds, isHeld: isHeld) { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7) }
        land.walker.greet(greeting.picture)
        if !isHeld, greeting.amount == 0 { settle() }
    }

    private func settle() {
        clock?.stop()
        clock = nil
    }

    private func letGo() {
        let isUnderstood = greeting.isUnderstood
        isHeld = false
        if isUnderstood { begin() }
    }

    // MARK: - Walking

    func begin() {
        guard stroll == nil, land.isInJournal, !land.asker.isDusk, land.land != nil else { return }
        UserPreferences.inkStrolled.value = true
        show(hint, nil)
        settle()
        greeting = InkGreeting()
        land.walker.greet(0)
        (stroll, passed, exact, hopped, last) = (InkStroll(), nil, land.position, 0, CACurrentMediaTime())
        UIApplication.shared.isIdleTimerDisabled = true
        // The touch that stops them is not meant for a walk.
        land.words.isUserInteractionEnabled = false
        let ride = InkRide(for: .infinity, of: land) { [weak self] _ in self?.step() }
        self.ride = ride
        land.ride = ride
    }

    /// The land goes another way now, or nobody looks any more.
    func rideChanged() { if let ride, land.ride !== ride { end() } }

    func stop() {
        rest()
        settle()
        if greeting.amount > 0 {
            greeting = InkGreeting()
            land.walker.greet(0)
        }
        guard stroll != nil else { return }
        if land.ride === ride { land.ride = nil }
        end()
        land.arrive()
    }

    private func end() {
        guard stroll != nil else { return }
        ride?.stop()
        (stroll, ride, passing) = (nil, nil, nil)
        UIApplication.shared.isIdleTimerDisabled = false
        land.words.isUserInteractionEnabled = true
        voice.stop()
        land.stopFading()
        show(words, nil)
    }

    private func step() {
        guard var now = stroll, let ground = land.land, let up = land.walkerUp else { return stop() }
        let time = CACurrentMediaTime(), seconds = min(0.1, time - last), scale = land.scale
        last = time
        let sounds = AudioSessionCoordinator.shared
        if land.isTouched() || now.isOver || !land.calm.isSeen || sounds.onCall.value || sounds.interrupted.value { return stop() }
        let gone = now.step(seconds, isListening: passing != nil)
        stroll = now
        // Without gliding the walker is where the land went to.
        let isStill = UIAccessibility.isReduceMotionEnabled, here = isStill ? land.lookingUp ?? up : up
        listen(at: here, on: ground, time)
        let end = land.scroll.contentSize.height - land.scroll.bounds.height
        if isStill {
            guard passing == nil, now.seconds - hopped > InkStroll.stay else { return }
            hopped = now.seconds
            guard let next = InkStroll.older(than: here, on: ground) else { return stop() }
            land.fade(to: next.up)
            return
        }
        exact += gone
        land.scroll.contentOffset.y = min(exact * scale, end)
        if exact * scale >= end { stop() }
    }

    // MARK: - What was said

    private func listen(at up: Double, on ground: InkLand, _ time: Double) {
        if let passing {
            if time > passing.until {
                voice.stop()
                self.passing = nil
            } else if !passing.isFading, time > passing.until - InkPassing.fade {
                voice.fade(for: InkPassing.fade)
                show(words, nil)
                self.passing?.isFading = true
            }
            return
        }
        guard let place = InkStroll.said(at: up, on: ground), place.walk.id != passed else { return }
        passed = place.walk.id
        guard let what = InkPassing(recordings(place.walk.id), isHeard: isAllowed(), hasSound: { InkQuiet.file($0) != nil }) else { return }
        passing = (what, time + what.seconds, false)
        if let path = what.path { voice.say(path) }
        if let text = what.words { show(words, text, over: land.y(place.up + max(place.half, 60) + 46)) }
    }

    /// Nil takes them away.
    private func show(_ label: UILabel, _ text: String?, over y: CGFloat = 0, at middle: CGFloat? = nil) {
        if let text {
            // Beside something it is narrow, and stays on the page.
            let page = land.scroll.bounds.width, width = page * (middle == nil ? 0.78 : 0.36), paper = land.paper
            label.text = text
            label.textColor = InkColors.ink(paper)
            label.layer.shadowColor = InkColors.paper(paper).cgColor
            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            label.frame = CGRect(x: max(8, min(page - width - 8, (middle ?? page / 2) - width / 2)), y: y - size.height, width: width, height: size.height)
        }
        UIView.animate(withDuration: 0.7, delay: 0, options: .beginFromCurrentState) {
            label.alpha = text == nil ? 0 : 1
            // While somebody speaks, everything that is written steps back.
            if label === self.words { self.land.words.alpha = text == nil ? 1 : 0.12 }
        }
    }

    // MARK: - Finding out

    /// Once in a visit is enough.
    func visit() { isTold = false }

    /// At most three times ever, and never again once they were sent off.
    func looksBack() {
        guard !isTold, !land.asker.isDusk, !UserPreferences.inkStrolled.value, UserPreferences.inkStrollHints.value < 3, stroll == nil, !isHeld else { return }
        isTold = true
        UserPreferences.inkStrollHints.value += 1
        show(hint, "Hold the walker", over: land.walker.center.y + 14 + hint.font.lineHeight)
        toldAt += 1
        let mine = toldAt
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.3) { [weak self] in
            // Another hint, or a finger, may have taken its place.
            guard let self, mine == toldAt, hint.text == "Hold the walker" else { return }
            show(hint, nil)
        }
    }
}
