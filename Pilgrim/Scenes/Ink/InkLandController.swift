import UIKit

/// The painted land as one scroll view. SwiftUI would build its own scroll view anew whenever the land moves from one tab
/// to another, and lose the place; this one is kept.
final class InkLandController: UIViewController, UIScrollViewDelegate {
    let scroll = UIScrollView()
    var onOpenWalk: (UUID) -> Void = { _ in }

    private let journal: InkJournal
    private var pages: [Int: UIImageView] = [:]
    private var signs: [Int: [UIView]] = [:]
    let branch = InkBranchView()
    private var lastOffset: CGFloat = 0
    private var touched: Int?
    private var laid: (land: InkLand, width: CGFloat, paper: InkPaper, text: UIContentSizeCategory)?

    var onOpenSeals: () -> Void {
        get { branch.onOpenSeals }
        set { branch.onOpenSeals = newValue }
    }

    func hang(_ walk: Walk?) { branch.hang(walk) }

    init(journal: InkJournal) {
        self.journal = journal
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
        view.addSubview(branch)
        watch()
    }

    /// Calls `update` whenever something it reads changes.
    private func watch() {
        withObservationTracking { update() } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        let frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: view.bounds.height - view.safeAreaInsets.bottom)
        let isMoved = branch.frame != frame || scroll.contentInset.top != top
        branch.frame = frame
        if scroll.contentInset.top != top {
            let isAtTop = scroll.contentOffset.y <= 1 - scroll.contentInset.top
            scroll.contentInset.top = top
            if isAtTop { scroll.contentOffset.y = -top }
        }
        update()
        // Other words may be under the branch now, although nobody scrolled.
        if isMoved { settle() }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        update()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Only the hand moves the branch, and not a walk that is added above.
        if scale > 0, scroll.isTracking || scroll.isDecelerating {
            branch.push((scroll.contentOffset.y - lastOffset) / scale)
            touch()
        }
        lastOffset = scroll.contentOffset.y
        lay()
    }

    /// Walks are felt as they pass the middle of the screen, and gates and cairns have a touch of their own.
    private func touch() {
        guard let land = laid?.land, !UIAccessibility.isReduceMotionEnabled else { return }
        let middle = land.height - (scroll.contentOffset.y + view.bounds.height / 2) / scale
        guard let index = land.place(at: middle, within: 20 / scale), index != touched else { return }
        touched = index
        switch InkTouch(land.places[index]) {
        case .gate: UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.8)
        case .cairn: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .long: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .plain: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { settle() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) { settle() }

    /// Tells the branch which words it would cover here.
    private func settle() {
        guard let land = laid?.land, scale > 0 else { return }
        let edge = land.height - (scroll.contentOffset.y + branch.bounds.height) / scale
        branch.settle(over: land.words.filter { $0.right > InkBranch.reach }.map { $0.bottom - edge...$0.top - edge })
    }

    // MARK: - Measures

    private var scale: CGFloat { view.bounds.width / EmakiCanvas.w }

    /// On whole pixels, or a hair of paper would show between two pages.
    private func y(_ up: Double, _ land: InkLand) -> CGFloat {
        let pixel = max(1, traitCollection.displayScale)
        return ((land.height - up) * scale * pixel).rounded() / pixel
    }

    // MARK: - Laying out

    private func update() {
        let paper = journal.paper, land = journal.land, images = journal.images
        view.backgroundColor = InkColors.paper(paper)
        guard let land, view.bounds.width > 0 else { return }
        let text = traitCollection.preferredContentSizeCategory
        if laid.map({ $0.land != land || $0.width != view.bounds.width || $0.paper != paper || $0.text != text }) ?? true {
            // Counted from the first walk, the walker stays where they were when a walk is added above.
            let place = laid.map { $0.land.height - (scroll.contentOffset.y + scroll.contentInset.top) / ($0.width / EmakiCanvas.w) }
            let wasAtTop = laid == nil || scroll.contentOffset.y <= 1 - scroll.contentInset.top
            laid = (land, view.bounds.width, paper, text)
            clear()
            scroll.contentSize = CGSize(width: view.bounds.width, height: y(0, land))
            let top = -scroll.contentInset.top
            scroll.contentOffset.y = wasAtTop ? top : max(top, y(place ?? 0, land) + top)
            branch.dress(for: .init(on: Date(), isSouthern: land.moons.last?.isSouthern ?? false), isNight: paper != .light)
            settle()
        }
        lay()
        for (number, page) in pages { page.image = images[number].map { UIImage(cgImage: $0) } }
    }

    private func clear() {
        (Array(pages.values) + signs.values.joined()).forEach { $0.removeFromSuperview() }
        pages = [:]
        signs = [:]
    }

    private func lay() {
        guard let land = laid?.land, land.pageCount > 0, scale > 0 else { return }
        let top = land.height - scroll.contentOffset.y / scale, bottom = top - view.bounds.height / scale
        func page(at up: Double) -> Int { min(land.pageCount - 1, max(0, Int(up / InkPage.height))) }
        let seen = page(at: bottom)...page(at: top), near = max(0, seen.lowerBound - 1)...min(land.pageCount - 1, seen.upperBound + 1)
        for number in pages.keys where !near.contains(number) {
            pages.removeValue(forKey: number)?.removeFromSuperview()
            signs.removeValue(forKey: number)?.forEach { $0.removeFromSuperview() }
        }
        for number in near where pages[number] == nil { add(number, of: land) }
        fade()
        journal.show(seen)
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
        scroll.insertSubview(page, at: 0)
        let titles = land.moons.filter { $0.title >= bottom && $0.title < top }.map { sign(for: $0, in: land) }
        let walks = land.places.reversed().filter { $0.up >= bottom && $0.up < top }.map { sign(for: $0, in: land) }
        signs[number] = titles + walks
        (titles + walks).forEach(scroll.addSubview)
    }

    // MARK: - Words

    private func sign(for moon: InkLand.Moon, in land: InkLand) -> UIView {
        let title = InkTitle(moon, count: land.places.count { $0.moon == moon.index }, paper: journal.paper)
        let width = CGFloat(moon.hasSky ? 440 : 620) * scale, height = title.height(for: width)
        let x: CGFloat = moon.hasSky ? (moon.isMoonLeft ? 278 : 720 - 440) : 72
        title.frame = CGRect(x: x * scale, y: y(moon.title, land), width: width, height: height)
        return title
    }

    private func sign(for place: InkLand.Place, in land: InkLand) -> UIView {
        let sign = InkWalkSign(place, paper: journal.paper) { [weak self] in self?.onOpenWalk($0) }
        let width = CGFloat(place.hasWater ? 330 : 300) * scale, water = CGFloat(place.hasWater ? 92 : 0) * scale
        let middle = land.wordsMiddle(of: place)
        sign.waterHeight = water * 2
        let height = water * 2 + sign.wordsHeight(for: width)
        sign.frame = CGRect(
            x: CGFloat(middle) * scale - width / 2, y: y(place.up, land) - (place.hasWater ? water : height / 2), width: width, height: height)
        return sign
    }
}
