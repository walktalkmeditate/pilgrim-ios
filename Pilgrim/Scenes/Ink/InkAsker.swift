import CoreStore
import UIKit

/// Dusk on the land, and a word that lights the walks it was said on.
@MainActor
final class InkAsker: NSObject, UITextFieldDelegate, UIGestureRecognizerDelegate {
    private unowned let land: InkLandController
    private(set) var isDusk = false
    private(set) var lights: [InkAsking.Light] = []
    private(set) var asking: InkAsking?
    /// Over the land and under what is lit, what is lit, and what does not move with the land.
    let dusk = UIView(), lamps = InkGlass(), front = InkAskFront()
    /// On a small screen the keyboard covers the lantern, and whoever touches the land wants to see it.
    let touch = UILongPressGestureRecognizer()
    private var asked = "", typing: Task<Void, Never>?, reading: Task<Void, Never>?

    /// What was written down of the recordings of every walk, and the words that come back in them.
    var said: () async -> [UUID: [String]] = { await InkAsker.transcripts() }
    var recurring: () async -> [String] = { await InkAsker.words() }

    init(_ land: InkLandController) {
        self.land = land
        super.init()
        dusk.isUserInteractionEnabled = false
        dusk.alpha = 0
        front.alpha = 0
        front.isHidden = true
        front.field.delegate = self
        (touch.minimumPressDuration, touch.cancelsTouchesInView, touch.delegate) = (0, false, self)
        touch.addTarget(self, action: #selector(landTouched))
        front.field.addAction(UIAction { [weak self] _ in self?.typed() }, for: .editingChanged)
        front.onward.addAction(UIAction { [weak self] _ in self?.goOn() }, for: .touchUpInside)
        front.onWord = { [weak self] word in
            self?.front.field.text = word
            self?.ask(word)
        }
    }

    @objc private func landTouched() { if touch.state == .began { front.field.resignFirstResponder() } }

    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool { front.field.isFirstResponder }
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // MARK: - Dusk and day

    func toggle() { if isDusk { day() } else { fall() } }

    private func fall() {
        guard !isDusk, land.isInJournal, land.land != nil else { return }
        isDusk = true
        land.stroller.stop()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        front.dress(land.paper)
        front.isHidden = false
        dusk.backgroundColor = InkAskFront.dark(land.paper)
        change()
        read()
    }

    func day() {
        guard isDusk else { return }
        isDusk = false
        [typing, reading].forEach { $0?.cancel() }
        (asking, lights, asked) = (nil, [], "")
        front.field.resignFirstResponder()
        front.field.text = nil
        show()
        change()
    }

    private func change() {
        let isDusk = isDusk
        land.branch.light(isDusk)
        land.duskChanged()
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0.3 : 1.5, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.dusk.alpha = isDusk ? (self.land.paper == .light ? 0.7 : 0.5) : 0
            self.front.alpha = isDusk ? 1 : 0
            // Everything that is written waits for the day.
            self.land.words.alpha = isDusk ? 0 : 1
        } completion: { _ in
            if !self.isDusk { self.front.isHidden = true }
        }
        UIAccessibility.post(notification: .screenChanged, argument: isDusk ? front.field : nil)
    }

    private func read() {
        reading?.cancel()
        reading = Task { [weak self] in
            guard let self, let ground = land.land else { return }
            let texts = await said(), words = await recurring()
            guard !Task.isCancelled else { return }
            let (asking, offered) = await Task.detached(priority: .userInitiated) {
                let asking = InkAsking(ground, said: texts)
                return (asking, asking.suggestions(from: words))
            }.value
            guard !Task.isCancelled, isDusk else { return }
            self.asking = asking
            front.offer(offered)
            // Somebody may have been faster.
            if let word = front.field.text, !word.isEmpty { ask(word, isGoing: word != asked) } else if offered.isEmpty { front.field.becomeFirstResponder() }
        }
    }

    /// The land is another now, because a walk was added or is gone.
    func landChanged() { if isDusk { read() } }

    // MARK: - Asking

    private func typed() {
        typing?.cancel()
        typing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled else { return }
            ask(front.field.text ?? "")
        }
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        typing?.cancel()
        field.resignFirstResponder()
        ask(field.text ?? "")
        return true
    }

    /// The land goes to the nearest light, unless it was only read again.
    func ask(_ word: String, isGoing: Bool = true) {
        guard let asking, isDusk else { return }
        asked = word
        lights = asking.lights(for: word)
        let isAsked = InkAsking.isEnough(word)
        front.tell(isAsked && lights.isEmpty ? "The land stays dark." : nil, hasNext: lights.count > 1)
        show()
        guard isAsked else { return }
        UIAccessibility.post(notification: .announcement, argument: lights.isEmpty ? "The land stays dark." : (lights.count == 1 ? "One walk" : "\(lights.count) walks"))
        guard isGoing, let up = land.lookingUp, let nearest = lights.min(by: { abs($0.place.up - up) < abs($1.place.up - up) }) else { return }
        land.glide(to: nearest.place.up) {}
    }

    /// The next older light, and after the oldest the newest again.
    func goOn() {
        guard let up = land.lookingUp, let next = lights.last(where: { $0.place.up < up - 1 }) ?? lights.last else { return }
        front.field.resignFirstResponder()
        land.glide(to: next.place.up) { [weak self] in
            UIAccessibility.post(notification: .layoutChanged, argument: self?.lamps.subviews.first { ($0 as? InkLamp)?.walk == next.place.walk.id })
        }
    }

    /// The lamps come up one after another, the nearest first.
    func show() {
        let old = lamps.subviews
        UIView.animate(withDuration: 0.4) { old.forEach { $0.alpha = 0 } } completion: { _ in old.forEach { $0.removeFromSuperview() } }
        old.forEach { $0.isUserInteractionEnabled = false }
        let up = land.lookingUp ?? 0, scale = land.scale
        // A word like "the" is everywhere, and nobody scrolls past more lamps than this.
        let near = lights.sorted { abs($0.place.up - up) < abs($1.place.up - up) }.prefix(300)
        for (index, light) in near.enumerated() {
            let lamp = InkLamp(light, isOnWater: light.place.hasWater) { [weak self] in self?.open(light.place.walk.id) }
            let width = 440 * scale, middle = light.place.hasWater ? light.place.x : land.land?.wordsMiddle(of: light.place) ?? light.place.x
            lamp.frame = CGRect(x: max(6, min(land.scroll.bounds.width - width - 6, middle * scale - width / 2)), y: land.y(light.place.up) - InkLamp.flame, width: width, height: 0)
            lamp.flameX = middle * scale - lamp.frame.minX
            lamp.frame.size.height = lamp.height(for: width)
            lamp.alpha = 0
            lamps.addSubview(lamp)
            UIView.animate(withDuration: 0.9, delay: min(2.4, Double(index) * 0.3), options: .allowUserInteraction) { lamp.alpha = 1 }
        }
        front.mark(lights.map { land.edge(of: $0.place.up) })
    }

    private func open(_ walk: UUID) {
        front.field.resignFirstResponder()
        land.onOpenWalk(walk)
    }

    // MARK: - Reading

    private static func transcripts() async -> [UUID: [String]] {
        await withCheckedContinuation { continuation in
            DataManager.dataStack.perform(asynchronous: { transaction -> [UUID: [String]] in
                var said: [UUID: [String]] = [:]
                for recording in try transaction.fetchAll(From<VoiceRecording>().orderBy(.ascending(\._startDate))) {
                    guard let walk = recording._workout.value?._uuid.value, let text = recording._transcription.value, !text.isEmpty else { continue }
                    said[walk, default: []].append(text)
                }
                return said
            }, completion: { continuation.resume(returning: (try? $0.get()) ?? [:]) })
        }
    }

    /// Already found for the intention, where the walker allows it.
    private static func words() async -> [String] {
        guard UserPreferences.threadsAfterWalks.value else { return [] }
        let walks = DataManager.voiceRecordingWalkIndex()
        return await Task.detached(priority: .userInitiated) {
            ThreadStore.build(contexts: TranscriptContextStore.shared.loadAll(), walks: walks)
                .map { ($0.displayTerm, Set($0.appearances.map(\.walkUUID)).count) }.filter { $0.1 > 1 }
                .sorted { ($0.1, $1.0) > ($1.1, $0.0) }.prefix(12).map(\.0)
        }.value
    }
}
