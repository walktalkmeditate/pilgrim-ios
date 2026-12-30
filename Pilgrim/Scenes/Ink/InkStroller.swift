import UIKit

/// Holding the walker, and their walk into the past. It has no clock of its own while nothing happens.
@MainActor
final class InkStroller: NSObject, UIGestureRecognizerDelegate {
    private unowned let land: InkLandController
    let hold = UILongPressGestureRecognizer()
    private(set) var greeting = InkGreeting()
    private(set) var stroll: InkStroll?
    private var isHeld = false, clock: InkRide?, ride: InkRide?, last = 0.0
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
        hold.addTarget(self, action: #selector(held))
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

    func lie(in ground: UIView) { [words, hint].forEach(ground.addSubview) }

    // MARK: - Holding

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { land.isWalker(at: touch.location(in: land.scroll)) }

    @objc private func held() {
        switch hold.state {
        case .began: greet()
        case .ended: letGo()
        case .cancelled, .failed: isHeld = false
        default: break
        }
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
        guard stroll == nil, land.isInJournal, land.land != nil else { return }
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
        isHeld = false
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
        show(words, nil)
    }

    private func step() {
        guard var now = stroll, let ground = land.land, let up = land.walkerUp else { return stop() }
        let time = CACurrentMediaTime(), seconds = min(0.1, time - last), scale = land.scale
        last = time
        if land.isTouched() || now.isOver || !land.calm.isSeen { return stop() }
        let gone = now.step(seconds, isListening: passing != nil)
        stroll = now
        listen(at: up, on: ground, time)
        let end = land.scroll.contentSize.height - land.scroll.bounds.height
        if UIAccessibility.isReduceMotionEnabled {
            guard passing == nil, now.seconds - hopped > InkStroll.stay else { return }
            hopped = now.seconds
            guard let next = InkStroll.older(than: up, on: ground) else { return stop() }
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
    private func show(_ label: UILabel, _ text: String?, over y: CGFloat = 0) {
        if let text {
            let width = land.scroll.bounds.width * 0.78, paper = land.paper
            label.text = text
            label.textColor = InkColors.ink(paper)
            label.layer.shadowColor = InkColors.paper(paper).cgColor
            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            label.frame = CGRect(x: (land.scroll.bounds.width - width) / 2, y: y - size.height, width: width, height: size.height)
        }
        UIView.animate(withDuration: 0.7, delay: 0, options: .beginFromCurrentState) {
            label.alpha = text == nil ? 0 : 1
            // While somebody speaks, everything that is written steps back.
            if label === self.words { self.land.words.alpha = text == nil ? 1 : 0.12 }
        }
    }

    // MARK: - Finding out

    /// At most three times ever, and never again once they were sent off.
    func looksBack() {
        guard !UserPreferences.inkStrolled.value, UserPreferences.inkStrollHints.value < 3, stroll == nil, !isHeld else { return }
        UserPreferences.inkStrollHints.value += 1
        show(hint, "Hold the walker", over: land.walker.center.y + 14 + hint.font.lineHeight)
        UIView.animate(withDuration: 0.9, delay: 3.6, options: .beginFromCurrentState) { self.hint.alpha = 0.01 }
    }
}
