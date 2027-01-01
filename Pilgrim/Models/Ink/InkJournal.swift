import Combine
import Foundation
import Observation
import UIKit

/// What the painted Journal shows. Keeps the pages near the screen, and paints the others while nobody waits for one.
@MainActor @Observable
final class InkJournal {
    enum State: Equatable { case opening, open, empty, failed }

    /// Pages kept on each side of those on screen, so that none comes into view unpainted.
    static let margin = 2

    private(set) var state = State.opening
    private(set) var land: InkLand?
    private(set) var images: [Int: CGImage] = [:]
    /// Pages that show what the land was before. They stay until they are painted again, so that nobody looks at bare paper.
    @ObservationIgnored private var old: Set<Int> = []
    private(set) var paper = InkPaper.light
    @ObservationIgnored private var stretch = 1.0
    /// How often the walks were asked for, and the latest of those whose answer is shown.
    @ObservationIgnored private var readings = 0
    @ObservationIgnored private var answered = 0
    /// Two colors for the photos whose flowers grow on the land, the walk whose photos come next, and those seen on the way.
    @ObservationIgnored private(set) var colors: [String: [[Double]]] = [:]
    @ObservationIgnored private var hasColors = false
    @ObservationIgnored private var photosFrom: Int? = 0
    @ObservationIgnored private var seen: [String: [[Double]]] = [:]
    @ObservationIgnored private(set) var roll: EmakiRoll?
    /// Nil until the screen has said what it shows. Before that the wrong end of the land would be painted first.
    @ObservationIgnored private var shown: ClosedRange<Int>?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var forgetting: AnyCancellable?
    private let studio: EmakiStudio

    init(studio: EmakiStudio = .shared) {
        self.studio = studio
        forgetting = NotificationCenter.default.publisher(for: EmakiShelf.forgot, object: studio.shelf)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.startOver() } }
    }

    /// A page may still show the walk that is gone.
    private func startOver() {
        images = [:]
        (colors, hasColors) = ([:], false)
        Task { await open() }
    }

    func open(now: Date = Date()) async {
        readings += 1
        let reading = readings
        do {
            let roll = try await studio.open(now: now), known = hasColors ? colors : await studio.knownColors()
            // A reading that began later knows more, even when it finished first. Nobody waits for one that is still on its way.
            guard reading > answered else { return }
            answered = reading
            if !hasColors { (colors, hasColors) = (known, true) }
            (photosFrom, seen) = (0, [:])
            lay(out: roll)
        } catch is CancellationError {
        } catch {
            guard reading == readings else { return }
            print("[Ink] Could not read the walks: \(error)")
            state = .failed
        }
    }

    private func lay(out roll: EmakiRoll) {
        let opened = InkLand(roll.book, shared: roll.shared, colors: colors, stretch: stretch)
        if opened != land { keep(from: land, in: opened) }
        (land, self.roll) = (opened, roll)
        state = opened.places.isEmpty ? .empty : .open
        studio.shelf.removePages(from: opened.pageCount)
        restart()
    }

    /// A page on which nothing moved is nearly right until it is painted again. The others would have water under the wrong words.
    private func keep(from before: InkLand?, in new: InkLand) {
        guard let before else { return }
        for number in images.keys {
            guard number < min(before.pageCount, new.pageCount) else { images[number] = nil; continue }
            let was = before.page(number, on: paper), page = new.page(number, on: paper)
            if was == page { continue }
            if page.holds(was) { old.insert(number) } else { images[number] = nil }
        }
        old.formIntersection(images.keys)
    }

    func use(_ paper: InkPaper, stretch: Double = 1) {
        if paper != self.paper {
            self.paper = paper
            images = [:]
            restart()
        }
        if stretch != self.stretch {
            self.stretch = stretch
            // Everything lies elsewhere now.
            images = [:]
            if let roll { lay(out: roll) }
        }
    }

    /// One walk with a painting of its own. Nil when it is no longer on the land.
    func scene(of walk: UUID) -> InkScene? {
        guard let land, let roll else { return nil }
        return InkScene(of: walk, in: roll, on: land, paper: paper)
    }

    /// While a walk is on nothing is painted, so this waits for its end. Nil when it cannot be painted.
    func image(of scene: InkScene) async -> CGImage? {
        while !Task.isCancelled {
            if let image = await studio.image(of: scene) { return image }
            guard studio.isResting else { return nil }
            try? await Task.sleep(for: .seconds(2))
        }
        return nil
    }

    /// Called while scrolling, with the pages that can be seen. Whatever is under way is finished first, because a page thrown
    /// away with every step would leave the land bare for as long as the scrolling lasts.
    func show(_ pages: ClosedRange<Int>) {
        guard pages != shown || work == nil else { return }
        shown = pages
        let near = wanted
        images = images.filter { near.contains($0.key) }
        old.formIntersection(near)
        if work == nil { restart() }
    }

    func rest() {
        work?.cancel()
        work = nil
    }

    private var wanted: [Int] {
        guard let land, land.pageCount > 0, let shown else { return [] }
        let last = land.pageCount - 1, middle = (shown.lowerBound + shown.upperBound) / 2
        let near = max(0, shown.lowerBound - Self.margin)...min(last, max(0, shown.upperBound + Self.margin))
        return near.sorted { (shown.contains($0) ? 0 : 1, abs($0 - middle), $0) < (shown.contains($1) ? 0 : 1, abs($1 - middle), $1) }
    }

    private func restart() {
        work?.cancel()
        guard shown != nil else { return }
        work = Task { [weak self] in await self?.paint() }
    }

    private func paint() async {
        guard let land, let roll else { return }
        let paper = paper, edition = roll.edition
        // Oldest last, because the Journal opens at the newest.
        var later = Array(0..<land.pageCount), failed: Set<Int> = []
        while !Task.isCancelled {
            // What is on the screen first, and there and elsewhere bare paper before what is only not new.
            let due = wanted.filter { !failed.contains($0) && (images[$0] == nil || old.contains($0)) }, inView = due.filter { shown?.contains($0) == true }
            if let number = inView.first(where: { images[$0] == nil }) ?? inView.first ?? due.first(where: { images[$0] == nil }) ?? due.first {
                let image = await studio.image(of: land.page(number, on: paper), edition: edition)
                if Task.isCancelled { return }
                if let image, wanted.contains(number) {
                    images[number] = image
                    old.remove(number)
                } else if image == nil {
                    failed.insert(number)
                }
            } else if let from = photosFrom {
                // Whoever opens the Journal sees the land first, and then the flowers come up.
                guard let looked = await studio.flowers(in: roll, from: from), !Task.isCancelled else { return }
                seen.merge(looked.found) { $1 }
                photosFrom = looked.next
                if looked.next == nil, seen != colors {
                    colors = seen
                    return lay(out: roll)
                }
            } else if let number = later.popLast() {
                _ = await studio.prepare(land.page(number, on: paper), edition: edition)
            } else {
                work = nil
                return
            }
        }
    }
}
