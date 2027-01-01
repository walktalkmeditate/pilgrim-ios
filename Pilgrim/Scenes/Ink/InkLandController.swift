import UIKit

/// The painted land as one scroll view, with Path as its first screen. SwiftUI would build its own scroll view anew whenever the
/// land moves from one tab to another, and lose the place; this one is kept.
final class InkLandController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    enum Side { case path, journal }

    let scroll = UIScrollView()
    var onOpenWalk: (UUID) -> Void = { _ in }
    /// With a day in the year that was asked for.
    var onOpenYears: (Date) -> Void = { _ in }
    /// The land came to rest on the other side than it was sent to, because a finger took it there.
    var onArrive: (Side) -> Void = { _ in }
    private(set) var side = Side.path

    private let journal: InkJournal
    private let path: InkPath
    /// Quote, choices and Begin.
    private let choices: UIViewController
    /// From back to front.
    let painting = InkPathStage()
    private let lights = InkPathLights()
    private let ground = UIView(), life = InkLifeView(), friend = InkWalkerView(), clockMist = InkClockMist(), mist = UIView()
    let words = UIView(), walker = InkWalkerView()
    /// A ride keeps itself going until it is stopped, so none may be let go of while it runs.
    var ride: InkRide? {
        didSet {
            guard oldValue !== ride else { return }
            oldValue?.stop()
            stroller.rideChanged()
        }
    }
    private(set) lazy var stroller = InkStroller(self)
    let ambience = InkAmbience()
    private(set) lazy var asker = InkAsker(self)
    private var isLeaving = false, isCrossing = false
    /// What moves by itself, and whether it does now.
    var calm = InkCalm() {
        didSet {
            guard calm != oldValue else { return }
            if !calm.isSeen {
                stroller.stop()
                ambience.stop()
            }
            // Whoever comes back to the land is there, although nobody touched it yet.
            if calm.isWanted, !oldValue.isWanted { calm.lastTouch = CACurrentMediaTime() }
            // It may be another day by now.
            if calm.isInFront, !oldValue.isInFront, isViewLoaded { update() }
            wake()
        }
    }
    private(set) var beat: InkRide? { didSet { if oldValue !== beat { oldValue?.stop() } } }
    private var strength = 0.0, lastBeat = 0.0, sitting = InkRest(), isLookingBack = false, printed = 0.0, isLeft = false
    /// Where on the land somebody was followed.
    private var honored: [Double] = []
    /// A finger is on the land.
    lazy var isTouched: () -> Bool = { [weak self] in self?.scroll.isTracking ?? false }
    /// Where the walker was when they were last drawn.
    private var standing = 0.0
    private var pages: [Int: UIImageView] = [:]
    private var signs: [Int: [UIView]] = [:]
    let branch = InkBranchView()
    private var lastOffset: CGFloat = 0
    private var touched: Int?
    /// The mode on Path. Choosing another is a touch, too.
    private var chosen = WalkMode.wander
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
    private var laid: (land: InkLand?, size: CGSize, paper: InkPaper, text: UIContentSizeCategory, unit: UnitLength, clock: CGFloat, today: Date)?

    var onOpenSeals: () -> Void {
        get { branch.onOpenSeals }
        set { branch.onOpenSeals = newValue }
    }

    func hang(_ walk: Walk?) { branch.hang(walk) }

    init(journal: InkJournal, path: InkPath, choices: UIViewController = UIViewController()) {
        (self.journal, self.path, self.choices) = (journal, path, choices)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.delegate = self
        scroll.showsVerticalScrollIndicator = false
        // Below, the land goes on behind the bar.
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.accessibilityIdentifier = "ink_journal"
        view.addSubview(scroll)
        addChild(choices)
        choices.view.backgroundColor = .clear
        [ground, painting, lights, life, asker.dusk, words, friend, walker, asker.lamps, choices.view].forEach(scroll.addSubview)
        friend.alpha = 0
        choices.didMove(toParent: self)
        stroller.lie(in: scroll, beside: view)
        ambience.isSomeoneSpeaking = { [weak self] in self?.stroller.voice.isSpeaking ?? false }
        walker.onActivate = { [weak self] in
            guard let stroller = self?.stroller else { return }
            if stroller.stroll == nil { stroller.begin() } else { stroller.stop() }
        }
        scroll.addGestureRecognizer(stroller.hold)
        scroll.addGestureRecognizer(asker.touch)
        asker.front.frame = view.bounds
        asker.front.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(asker.front)
        view.addSubview(branch)
        branch.onAsk = { [weak self] in self?.asker.toggle() }
        branch.hasAir = { [weak self] in self?.strength ?? 0 > 0 }
        view.addSubview(clockMist)
        mist.alpha = 0
        mist.isUserInteractionEnabled = false
        mist.frame = view.bounds
        mist.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(mist)
        pinch.delegate = self
        view.addGestureRecognizer(pinch)
        watch()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        calm.isOnScreen = true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        calm.isOnScreen = false
    }

    /// Calls `update` whenever something it reads changes.
    private func watch() {
        withObservationTracking { update() } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // For a moment, on its way from tab to tab, the land has no window and no bar.
        guard view.window != nil else { return }
        let frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: view.bounds.height - view.safeAreaInsets.bottom)
        let isMoved = branch.frame != frame
        branch.frame = frame
        update()
        // Other words may be under the branch now, although nobody scrolled.
        if isMoved { settle() }
        setOff()
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        setOff()
    }

    /// The way that had to wait until the land was on the screen again.
    private func setOff() {
        guard isLeaving, view.window != nil, laid != nil else { return }
        isLeaving = false
        go(to: side, isSeen: true)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        update()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // The hand moves the branch, and so does the ride, but not a walk that is added above.
        if scale > 0, scroll.isTracking || scroll.isDecelerating || ride != nil {
            calm.lastTouch = CACurrentMediaTime()
            branch.push((scroll.contentOffset.y - lastOffset) / scale)
            if ride == nil { touch() }
            sound()
        }
        lastOffset = scroll.contentOffset.y
        lay()
    }

    /// Path is where somebody is about to set out, and it is silent.
    private func sound() {
        guard calm.isSeen, isInJournal, let land = laid?.land, let up = walkerUp else { return }
        ambience.moved(to: InkSounds.at(up, on: land))
    }

    /// Walks are felt as they pass the middle of the screen, and gates and cairns have a touch of their own.
    private func touch() {
        guard let land = laid?.land, let way, position > way.journal, !UIAccessibility.isReduceMotionEnabled else { return }
        let middle = up(at: scroll.contentOffset.y + view.bounds.height / 2, land)
        guard let index = land.place(at: middle, within: 20 / scale), index != touched else { return }
        touched = index
        switch InkTouch(land.places[index]) {
        case .gate: UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.8)
        case .cairn: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .long: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .plain: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { stopRide() }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset target: UnsafeMutablePointer<CGPoint>) {
        guard let way, scale > 0 else { return }
        let rest = way.rest(target.pointee.y / scale, from: position)
        if rest <= way.journal { target.pointee.y = rest * scale }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { arrive() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { arrive() }
    /// VoiceOver moves the land without a finger on it, and so does a touch on the clock.
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { arrive() }

    /// The top of the land is Path, and a touch on the clock means the top of the Journal.
    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        guard let way, position > way.journal else { return false }
        stopRide()
        scroll.setContentOffset(CGPoint(x: 0, y: way.journal * scale), animated: !UIAccessibility.isReduceMotionEnabled)
        return false
    }

    /// Tells the branch which words it would cover here.
    private func settle() {
        guard let land = laid?.land, scale > 0 else { return }
        let edge = up(at: scroll.contentOffset.y + branch.bounds.height, land)
        branch.settle(over: (land.words + land.suns.map(\.sign)).filter { $0.right > InkBranch.reach }.map { $0.bottom - edge...$0.top - edge })
    }

    /// The first of two fingers moves the land already.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { gesture === pinch }

    /// Whoever steps back far enough sees the whole year.
    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        guard pinch.state == .changed, pinch.scale < 0.72, side == .journal, let land = laid?.land, let way, position >= way.journal * 0.9 else { return }
        // Once for each pinch.
        pinch.isEnabled = false
        pinch.isEnabled = true
        let middle = up(at: scroll.contentOffset.y + view.bounds.height / 2, land)
        guard let nearest = land.places.min(by: { abs($0.up - middle) < abs($1.up - middle) }) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onOpenYears(nearest.walk.start)
    }

    // MARK: - From Path to the Journal and back

    private var way: InkWay? {
        guard let room = path.today?.room ?? room, scale > 0 else { return nil }
        guard let land = laid?.land else { return InkWay(room: room, last: room.foot) }
        return InkWay(room: room, last: room.foot + room.clock + land.height - (land.door?.bend ?? 260), end: room.clock + land.height)
    }

    /// How far the land has been moved up, on a page 1000 wide.
    var position: Double { scale > 0 ? scroll.contentOffset.y / scale : 0 }

    /// `isSeen` when the walker looks on. From Settings there is nothing to see of the way.
    func go(to side: Side, isSeen: Bool) {
        fades += 1
        if side != self.side {
            sitting.visit()
            stroller.visit()
        }
        if side == .path { asker.day() }
        self.side = side
        calm.isOnPath = side == .path
        calm.lastTouch = CACurrentMediaTime()
        hide()
        // The mist opens wherever the walker wants to be by then.
        guard let way, laid?.land != nil, !isCrossing else { return }
        let target = side == .path ? 0 : way.journal
        // A tab that changes because a finger brought the land there finds it there, or further on.
        guard side == .path ? position > 0.5 : position < way.journal - 0.5 else { return }
        stopRide()
        guard isSeen else {
            scroll.contentOffset.y = target * scale
            return arrive()
        }
        // The system takes the land out of one tab before it puts it into the next, and just then the tab changes.
        isLeaving = view.window == nil
        if isLeaving { return }
        if UIAccessibility.isReduceMotionEnabled || !way.isRide(from: position) { return cross() }
        let start = position, span = InkWay.duration * max(0.45, min(1, abs(target - start) / way.journal))
        // Without this a throw would run on under the ride.
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        ride = InkRide(for: span, of: self) { [weak self] time in
            guard let self else { return }
            // A touch takes the land out of the ride's hand at once.
            if isTouched() { return hold() }
            scroll.contentOffset.y = EmakiMath.mix(start, target, InkWay.eased(time)) * scale
            if time >= 1 {
                stopRide()
                arrive()
            }
        }
    }

    /// Whoever touches the land and lets go again without a pull still gets where they were going.
    private func hold() {
        ride = InkRide(for: .infinity, of: self) { [weak self] _ in
            guard let self, !isTouched() else { return }
            stopRide()
            guard !scroll.isDragging, !scroll.isDecelerating, let way else { return }
            let nearer: Side = position < way.journal / 2 ? .path : .journal
            if nearer != side {
                side = nearer
                calm.isOnPath = nearer == .path
                onArrive(nearer)
            }
            go(to: nearer, isSeen: true)
        }
    }

    private func stopRide() {
        fades += 1
        ride?.stop()
        ride = nil
    }

    /// Mist closes, and opens again on the other side.
    private func cross() {
        isCrossing = true
        view.isUserInteractionEnabled = false
        // A throw would run on under the mist.
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        UIView.animate(withDuration: 0.28, delay: 0, options: .curveEaseIn) { self.mist.alpha = 1 } completion: { _ in
            self.isCrossing = false
            if let way = self.way { self.scroll.contentOffset.y = (self.side == .path ? 0 : max(way.journal, self.position)) * self.scale }
            self.arrive()
            self.view.isUserInteractionEnabled = true
            UIView.animate(withDuration: 0.4, delay: 0.06, options: .curveEaseOut) { self.mist.alpha = 0 }
        }
    }

    func arrive() {
        settle()
        rest()
        // Where nothing moves by itself nobody looks back, and it has to be said without that.
        if calm.isSeen, !calm.isWanted, isInJournal { stroller.looksBack() }
        guard let way else { return }
        let here: Side = position < way.journal / 2 ? .path : .journal
        if here != side {
            side = here
            hide()
            onArrive(here)
        }
    }

    private func rest() {
        melt()
        walker.rest()
    }

    /// Nobody should have to swipe through a whole Journal that is not on the screen.
    private func hide() {
        choices.view.accessibilityElementsHidden = side == .journal
        words.accessibilityElementsHidden = side == .path
        branch.accessibilityElementsHidden = side == .path
        walker.speak(side == .journal && laid?.land != nil)
    }

    // MARK: - What moves by itself

    /// Twenty pictures a second, for as long as somebody looks.
    private func wake() {
        guard beat == nil, calm.isAwake(at: CACurrentMediaTime()), isViewLoaded else { return }
        lastBeat = CACurrentMediaTime()
        beat = InkRide(for: .infinity, rate: 20, of: self) { [weak self] _ in self?.live() }
    }

    private func live() {
        let now = CACurrentMediaTime(), seconds = min(0.2, now - lastBeat)
        lastBeat = now
        strength = EmakiMath.clamp(strength + seconds * (calm.isAwake(at: now) ? 1 : -1.2))
        guard strength > 0 || calm.isAwake(at: now) else { return beat = nil }
        guard let way, scale > 0 else { return }
        let height = view.bounds.height / scale, middle = position + height * 0.5
        life.show(air(at: middle), at: now, after: seconds, top: position, height: height,
                  scale: scale, strength: strength)
        if position < way.journal { lights.live(at: now, scale: scale, strength: strength) }
        let isMoving = scroll.isTracking || scroll.isDecelerating || ride != nil
        sitting.pass(seconds, isMoving: isMoving, isOnPath: position < way.journal * 0.9)
        guard !isMoving, stroller.greeting.amount == 0 else { return }
        walker.sit(sitting.picture)
        if sitting.isLookingBack != isLookingBack {
            isLookingBack.toggle()
            walker.look(back: isLookingBack)
            if isLookingBack { stroller.looksBack() }
        }
        walker.breathe(sin(now * 1.1))
        friend.follow(walker, behind: 0)
    }

    /// The season's, or on Path the weather of the last walk.
    private func air(at y: Double) -> InkAir? {
        if let today = path.shown, y < today.end {
            if today.weather == .rain { return .rain }
            if today.weather == .snow { return .snow }
        }
        return day(at: y).flatMap { InkAir(day: $0, isDark: isDark(at: y)) }
    }

    /// The season where somebody is, counted from the top of Path.
    private func day(at y: Double) -> Double? {
        guard let today = path.shown ?? path.today else { return nil }
        return y < today.end ? today.dayOfYear : laid?.land?.day(at: today.up(at: y))
    }

    private func isDark(at y: Double) -> Bool { journal.paper != .light || (y < (path.shown?.end ?? 0) && path.shown?.night ?? 0 > 0.5) }

    /// Snow keeps their steps for a while.
    private func leavePrints(at feet: Double, _ trail: (Double) -> Double) {
        guard abs(feet - printed) >= 24, let day = day(at: feet), InkAir(day: day, isDark: false) == .snow else { return }
        if abs(feet - printed) < 200 {
            isLeft.toggle()
            let slope = trail(feet + 8) - trail(feet - 8)
            life.leavePrint(x: trail(feet) + (isLeft ? -6 : 6), y: feet, turn: -atan2(slope, 16) + (feet > printed ? .pi : 0), scale: scale)
        }
        printed = feet
    }

    /// Beside a walk that followed somebody there are two of them. The other one turns off after it.
    private func keepCompany(at feet: Double, _ today: InkToday, _ trail: (Double) -> Double) {
        let up = today.up(at: feet), nearest = honored.map { abs($0 - up) }.min() ?? .infinity
        let company = 1 - EmakiMath.smoothstep(130, 260, nearest)
        friend.alpha = company
        friend.isHidden = company == 0
        guard company > 0 else { return }
        let there = feet - 66
        friend.stand(112 * scale, lantern: 0)
        friend.center = CGPoint(x: (trail(there) + 70 * (1 - company)) * scale, y: there * scale)
        friend.follow(walker, behind: 3)
    }

    // MARK: - For the one who strolls

    var land: InkLand? { laid?.land }
    var paper: InkPaper { journal.paper }
    var isInJournal: Bool { way.map { position >= $0.journal * 0.9 } ?? false }
    /// How high on the land the walker stands.
    var walkerUp: Double? {
        guard let way, let land else { return nil }
        return up(at: way.walker(at: position) * scale, land)
    }

    /// The walker lights a lantern of their own.
    func duskChanged() { UIView.animate(withDuration: 1.2) { self.melt() } }

    /// The one gone to last, and where the land lay for it. Near the house the walker is already further on than the land.
    private var gone: (up: Double, position: Double)?

    /// How high somebody is on the land. It is the place they went to for as long as the land still lies there.
    var lookingUp: Double? {
        if let gone, abs(gone.position - position) < 30 { return gone.up }
        guard let way, let land else { return nil }
        return up(at: way.looked(position) * scale, land)
    }

    func isWalker(at point: CGPoint) -> Bool { isInJournal && !asker.isDusk && !walker.isHidden && walker.body.contains(walker.convert(point, from: scroll)) }

    /// Gets them up from the ground. True once they stand.
    func rise(_ seconds: Double) -> Bool {
        sitting.pass(seconds, isMoving: true, isOnPath: false)
        walker.sit(sitting.picture)
        return sitting.picture == 0
    }

    func water(at point: CGPoint) -> InkLand.Place? {
        guard isInJournal, !asker.isDusk, let land, scale > 0 else { return nil }
        return land.water(x: point.x / scale, up: up(at: point.y, land), reach: 24 / scale)
    }

    /// All of the land beside the screen, from the newest walk under the clock to the oldest above the bar.
    func edge(of up: Double) -> CGFloat {
        let top = clock + 24, bottom = view.bounds.height - view.safeAreaInsets.bottom - 24
        return top + (bottom - top) * (land.map { 1 - up / max(1, $0.height) } ?? 0)
    }

    /// Near water is glided to, and far away the land changes behind mist: nobody wants to see a year go by in three seconds.
    func glide(to up: Double, then arrived: @escaping () -> Void) {
        guard let way, let land else { return }
        let start = position, target = way.position(for: landTop / scale + land.height - up), far = abs(target - start)
        stopRide()
        guard !UIAccessibility.isReduceMotionEnabled, far < view.bounds.height / scale * 3 else { return fade(to: up, then: arrived) }
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        ride = InkRide(for: max(0.9, min(3, 0.7 + far * 0.0005)), of: self) { [weak self] time in
            guard let self else { return }
            if isTouched() {
                stopRide()
                return arrive()
            }
            scroll.contentOffset.y = EmakiMath.mix(start, target, InkWay.eased(time)) * scale
            if time >= 1 {
                stopRide()
                gone = (up, position)
                arrive()
                arrived()
            }
        }
    }

    private var isPainted: Bool {
        guard let land, land.pageCount > 0 else { return true }
        func page(_ y: CGFloat) -> Int { min(land.pageCount - 1, max(0, Int(up(at: y, land) / InkPage.height))) }
        return (page(scroll.contentOffset.y + view.bounds.height)...page(scroll.contentOffset.y)).allSatisfy { journal.images[$0] != nil }
    }

    func y(_ up: Double) -> CGFloat { land.map { y(up, $0) } ?? 0 }

    /// Goes up with everything else that moves the land, so that a jump behind the mist knows that it is not wanted any more.
    private var fades = 0

    /// The mist goes, unless another way needs it.
    private func lift() {
        guard !isCrossing else { return }
        UIView.animate(withDuration: 0.45, delay: 0, options: .allowUserInteraction) { self.mist.alpha = 0 }
    }

    func stopFading() { fades += 1 }

    /// Where nothing may glide the land changes behind a little mist.
    func fade(to up: Double, then arrived: @escaping () -> Void = {}) {
        guard let way, let land else { return }
        let target = way.position(for: landTop / scale + land.height - up)
        fades += 1
        let mine = fades
        // A throw would run on under the mist.
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        UIView.animate(withDuration: 0.35, delay: 0, options: .allowUserInteraction) { self.mist.alpha = 1 } completion: { _ in
            // A finger, another tab or a ride has the land now, and it goes nowhere behind their back.
            guard mine == self.fades else { return self.lift() }
            self.scroll.contentOffset.y = target * self.scale
            self.gone = (up, self.position)
            Task {
                // Far away nothing may be painted yet, and there would be only bare paper behind the mist.
                for _ in 0..<50 where !self.isPainted && mine == self.fades { try? await Task.sleep(for: .milliseconds(50)) }
                self.lift()
                guard mine == self.fades else { return }
                self.arrive()
                arrived()
            }
        }
    }

    // MARK: - Measures

    var scale: CGFloat { view.bounds.width / EmakiCanvas.w }
    private var room: InkToday.Room?
    private var clock: CGFloat { view.window?.safeAreaInsets.top ?? 0 }

    /// The choices tell how much of the screen they need.
    var choicesTop: CGFloat = 0 { didSet { if choicesTop != oldValue { measure() } } }

    private func measure() {
        guard scale > 0, view.window != nil else { return }
        let foot = view.bounds.height / scale, stand = choicesTop > 0 ? max(foot * 0.45, choicesTop / scale - 42) : foot * 0.72
        path.keepClear(top: clock, bottom: view.safeAreaInsets.bottom)
        let room = InkToday.Room(stand: stand.rounded(), foot: foot, clock: clock / scale)
        self.room = room
        if choicesTop > 0 { path.fit(room) }
    }

    /// Where the land begins, under Path.
    private var landTop: CGFloat { view.bounds.height + clock }
    private func up(at y: CGFloat, _ land: InkLand) -> Double { land.height - (y - landTop) / scale }

    /// On whole pixels, or a hair of paper would show between two pages.
    private func y(_ up: Double, _ land: InkLand) -> CGFloat {
        let pixel = max(1, traitCollection.displayScale)
        return ((landTop + (land.height - up) * scale) * pixel).rounded() / pixel
    }

    // MARK: - Laying out

    private func update() {
        let paper = journal.paper, land = journal.state == .open ? journal.land : nil, images = journal.images
        // Another hour or choice is on its way, and the painting before stays until it is there. A walk that is gone takes it along.
        if path.mode != chosen {
            chosen = path.mode
            calm.lastTouch = CACurrentMediaTime()
        }
        let windows = path.images[path.mode] ?? (path.images.isEmpty ? [] : nil), today = path.today, figures = path.walker
        view.backgroundColor = InkColors.paper(paper)
        mist.backgroundColor = InkColors.paper(paper)
        guard view.bounds.width > 0, view.window != nil else { return }
        measure()
        let text = traitCollection.preferredContentSizeCategory, unit = UserPreferences.distanceMeasurementType.safeValue, size = view.bounds.size, day = Calendar.current.startOfDay(for: Date())
        if laid.map({ $0.land != land || $0.size != size || $0.paper != paper || $0.text != text || $0.unit != unit || $0.clock != clock || $0.today != day }) ?? true {
            // Counted from the first walk, the walker stays where they were when a walk is added above.
            let place = laid.flatMap { old -> Double? in
                guard let land = old.land, old.size.width > 0 else { return nil }
                let below = (scroll.contentOffset.y - old.size.height) / (old.size.width / EmakiCanvas.w)
                return below > 1 ? land.height - below : nil
            }
            // Between Path and the Journal nothing above them changes.
            let isUnderWay = laid?.size == size && (ride != nil || scroll.isTracking || scroll.isDecelerating), here = scroll.contentOffset.y
            laid = (land, size, paper, text, unit, clock, day)
            clear()
            honored = land?.honored ?? []
            life.isDark = paper != .light
            let height = land.map { y(0, $0) } ?? size.height
            scroll.contentSize = CGSize(width: size.width, height: height)
            [ground, life, asker.dusk, words, asker.lamps].forEach { $0.frame = CGRect(x: 0, y: 0, width: size.width, height: height) }
            choices.view.frame = CGRect(origin: .zero, size: size)
            painting.frame = CGRect(origin: .zero, size: size)
            lights.frame = painting.frame
            scroll.contentOffset.y = if let land, let place {
                size.height + (land.height - place) * scale
            } else if land != nil, isUnderWay {
                here
            } else {
                land != nil && side == .journal ? size.height : 0
            }
            branch.dress(for: .init(on: Date(), isSouthern: land?.moons.last?.isSouthern ?? false), isNight: paper != .light)
            hide()
            settle()
            if !isUnderWay { rest() }
            asker.landChanged()
        }
        if let windows { painting.show(windows, isStill: UIAccessibility.isReduceMotionEnabled, isAtOnce: journal.state == .opening) }
        if let figures { walker.dress(position < size.height / scale / 2 ? figures.here : figures.below) }
        if let figures { friend.dress(figures.below) }
        walker.isHidden = figures == nil || (path.shown ?? today) == nil
        life.waters[-1] = path.shown.flatMap(Self.water).map { [$0] } ?? []
        life.lanterns[-1] = path.shown.map(Self.lanterns) ?? []
        life.isRainLight = path.shown?.isDarkAbove ?? (paper != .light)
        let lantern = path.remembered == nil ? nil : path.lantern
        // Not before there is water that it could float on.
        if let shown = path.shown { lights.show(shown, isSomeoneOut: path.isSomeoneOut, lantern: lantern, scale: scale) }
        lights.isHidden = path.shown == nil
        lay()
        for (number, page) in pages where page.image?.cgImage !== images[number] {
            let image = images[number].map { UIImage(cgImage: $0) }
            guard page.image != nil, image != nil, !UIAccessibility.isReduceMotionEnabled else { page.image = image; continue }
            UIView.transition(with: page, duration: 0.5, options: [.transitionCrossDissolve, .allowUserInteraction]) { page.image = image }
        }
    }

    private func clear() {
        (Array(pages.values) + signs.values.joined()).forEach { $0.removeFromSuperview() }
        pages = [:]
        signs = [:]
        life.forget()
    }

    private func lay() {
        melt()
        guard let land = laid?.land, land.pageCount > 0, scale > 0 else { return }
        let top = up(at: scroll.contentOffset.y, land), bottom = up(at: scroll.contentOffset.y + view.bounds.height, land)
        func page(at up: Double) -> Int { min(land.pageCount - 1, max(0, Int(up / InkPage.height))) }
        let seen = page(at: bottom)...page(at: top), near = max(0, seen.lowerBound - 1)...min(land.pageCount - 1, seen.upperBound + 1)
        for number in pages.keys where !near.contains(number) {
            pages.removeValue(forKey: number)?.removeFromSuperview()
            signs.removeValue(forKey: number)?.forEach { $0.removeFromSuperview() }
            life.waters[number] = nil
            life.lanterns[number] = nil
        }
        for number in near where pages[number] == nil { add(number, of: land) }
        fade()
        journal.show(seen)
    }

    /// What belongs to Path goes, what belongs to the Journal comes, and the walker walks between them.
    private func melt() {
        guard let way else { return }
        let strength = way.strength(at: position), arrived = EmakiMath.smoothstep(0.55, 1, position / way.journal)
        choices.view.alpha = strength
        choices.view.isUserInteractionEnabled = strength > 0.6
        // The clock stays dark in the light theme, also over a night sky.
        clockMist.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: clock + 12)
        let isNeeded = path.shown.map { $0.isDarkAbove && $0.paper == .light } ?? false
        clockMist.alpha = asker.isDusk && paper == .light ? 0.85 : (isNeeded ? 1 - EmakiMath.smoothstep(0.5, 0.9, position / way.journal) : 0)
        branch.alpha = arrived
        branch.isHidden = arrived == 0 || laid?.land == nil
        guard let today = path.shown ?? path.today else { return }
        let feet = way.walker(at: position), gone = feet - standing
        func trail(_ y: Double) -> Double {
            y < today.end ? today.trail(at: y) : (laid?.land).map { $0.trail(at: today.up(at: y)) } ?? today.trail(at: y)
        }
        if abs(gone) > 0.3 {
            let slope = (trail(feet + 8) - trail(feet - 8)) * (gone < 0 ? -1 : 1)
            // A place far away is not walked to.
            if abs(gone) < way.journal, !UIAccessibility.isReduceMotionEnabled {
                walker.walk(gone, isTurned: slope < 0)
                leavePrints(at: feet, trail)
            }
            standing = feet
        }
        if let figures = path.walker { walker.dress(position < way.journal / 2 ? figures.here : figures.below) }
        walker.stand(way.walkerHeight(at: position) * scale, lantern: max(asker.isDusk ? 1 : 0, today.sunElevation < 0 ? 1 - EmakiMath.clamp(position / way.journal * 1.4) : 0))
        walker.center = CGPoint(x: trail(feet) * scale, y: feet * scale)
        keepCompany(at: feet, today, trail)
    }

    /// Words are gone before they reach the clock.
    private func fade() {
        let edge = scroll.contentOffset.y + (view.window?.windowScene?.statusBarManager?.statusBarFrame.height ?? 0)
        for case let sign as InkFading in signs.values.joined() { sign.show(max(0, min(1, (sign.frame.minY + sign.wordsTop - edge) / 16))) }
    }

    private func add(_ number: Int, of land: InkLand) {
        let bottom = Double(number) * InkPage.height, top = bottom + InkPage.height
        let page = UIImageView(frame: CGRect(x: 0, y: y(top, land), width: view.bounds.width, height: y(bottom, land) - y(top, land)))
        page.image = journal.images[number].map { UIImage(cgImage: $0) }
        pages[number] = page
        ground.addSubview(page)
        let titles = land.moons.filter { $0.title >= bottom && $0.title < top }.map { sign(for: $0, in: land) }
        let house = land.door.flatMap { $0.up >= bottom && $0.up < top ? [sign(for: $0, in: land)] : nil } ?? []
        let walks = land.places.reversed().filter { $0.up >= bottom && $0.up < top }.map { sign(for: $0, in: land) }
        let turnings = land.suns.filter { $0.sign.top >= bottom && $0.sign.top < top }.map { sign(for: $0, in: land) }
        signs[number] = titles + turnings + walks + house
        (titles + turnings + walks + house).forEach(words.addSubview)
        // Counted from the top of Path, as everything is that moves.
        func down(_ up: Double) -> Double { landTop / scale + land.height - up }
        life.waters[number] = land.waters(from: bottom, to: top).map { water in
            .init(spots: InkGlint.spots(on: water.walk, x: water.x, y: down(water.up), width: water.width, tilt: water.tilt), width: water.width,
                  seed: Int(water.up))
        }
        life.lanterns[number] = land.lanterns(from: bottom, to: top).map { .init(x: $0.x, y: down($0.up), radius: $0.radius) }
        // At the turn of the year somebody has lit the window. Behind the door are the years, and their films.
        if let door = land.door, door.up >= bottom, door.up < top, InkFilm.isSeason(Date()) {
            life.lanterns[number]?.append(.init(x: door.x + InkPage.Door.window.x, y: down(door.up + InkPage.Door.window.up), radius: 30))
        }
    }

    private static func water(of today: InkToday) -> InkLifeView.Water? {
        today.water.map { walk in
            let place = today.waterPlace
            return .init(spots: InkGlint.spots(on: walk, x: place.x, y: place.y, width: place.width, tilt: place.tilt), width: place.width, seed: 1)
        }
    }

    private static func lanterns(of today: InkToday) -> [InkLifeView.Lantern] {
        zip(today.marks, InkToday.spots).compactMap { mark, spot in
            guard mark.trace.kind == .lantern else { return nil }
            let light = InkPage.lantern(of: .init(x: spot.x, base: 0, height: spot.height, trace: mark.trace, dayOfYear: 0, seed: 0))
            return .init(x: light.x, y: today.room.stand + spot.down - light.up, radius: light.radius)
        }
    }

    // MARK: - Words

    private func sign(for moon: InkLand.Moon, in land: InkLand) -> UIView {
        let title = InkTitle(moon, count: land.places.count { $0.moon == moon.index }, paper: journal.paper)
        let width = CGFloat(moon.hasSky ? 440 : 620) * scale, height = title.height(for: width)
        let x: CGFloat = moon.hasSky ? (moon.isMoonLeft ? 278 : 720 - 440) : 72
        title.frame = CGRect(x: x * scale, y: y(moon.title, land), width: width, height: height)
        return title
    }

    private func sign(for sun: InkLand.Sun, in land: InkLand) -> UIView {
        let height = (sun.sign.top - sun.sign.bottom) * scale, sign = InkTurningSign(sun.turning, height: height, paper: journal.paper)
        sign.frame = CGRect(x: sun.sign.left * scale, y: y(sun.sign.top, land), width: (sun.sign.right - sun.sign.left) * scale, height: height)
        return sign
    }

    private func speak(_ place: InkLand.Place) {
        let name = "ink_walk_\(place.walk.id.uuidString.prefix(8))"
        UIAccessibility.post(notification: .layoutChanged, argument: signs.values.joined().first { $0.accessibilityIdentifier == name })
    }

    private func sign(for door: InkPage.Door, in land: InkLand) -> UIView {
        let sign = InkDoorSign(land.places.first?.walk.start ?? Date(), paper: journal.paper) { [weak self] in self?.onOpenYears(land.places.first?.walk.start ?? Date()) }
        let width = 460 * scale, top = y(door.up + 170, land)
        sign.houseHeight = y(door.up - 95, land) - top
        // The house is beside the middle, and the touch reaches over both.
        sign.frame = CGRect(x: 270 * scale, y: top, width: width, height: sign.houseHeight + sign.wordsHeight(for: width))
        return sign
    }

    private func sign(for place: InkLand.Place, in land: InkLand) -> UIView {
        let sign = InkWalkSign(place, paper: journal.paper) { [weak self] in self?.onOpenWalk($0) }
        if land.next(after: place) != nil {
            sign.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Next walk from here") { [weak self] _ in
                guard let self, let next = land.next(after: place) else { return false }
                glide(to: next.up) { self.speak(next) }
                return true
            }]
        }
        let width = CGFloat(place.hasWater ? 330 : 300) * scale, water = CGFloat(place.hasWater ? 92 : 0) * scale
        let middle = land.wordsMiddle(of: place)
        sign.waterHeight = water * 2
        let height = water * 2 + sign.wordsHeight(for: width)
        sign.frame = CGRect(
            x: CGFloat(middle) * scale - width / 2, y: y(place.up, land) - (place.hasWater ? water : height / 2), width: width, height: height)
        return sign
    }
}
