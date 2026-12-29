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
    private(set) var paper = InkPaper.light
    @ObservationIgnored private var stretch = 1.0
    @ObservationIgnored private var readings = 0
    /// Two colors for the photos whose flowers grow on the land, and whether every photo has been looked at.
    @ObservationIgnored private var colors: [String: [[Double]]] = [:]
    @ObservationIgnored private var hasLookedAtPhotos = false
    @ObservationIgnored private var roll: EmakiRoll?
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
        colors = [:]
        Task { await open() }
    }

    func open(now: Date = Date()) async {
        readings += 1
        let reading = readings
        do {
            let roll = try await studio.open(now: now)
            // Another reading began after this one and knows more, even when it finished first.
            guard reading == readings else { return }
            if colors.isEmpty { colors = roll.colors }
            hasLookedAtPhotos = false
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
        if opened != land { images = kept(from: land, in: opened) }
        (land, self.roll) = (opened, roll)
        state = opened.places.isEmpty ? .empty : .open
        studio.shelf.removePages(from: opened.pageCount)
        restart()
    }

    /// Pages that look the same stay on screen while the new ones are painted.
    private func kept(from old: InkLand?, in new: InkLand) -> [Int: CGImage] {
        guard let old else { return [:] }
        return images.filter { $0.key < min(old.pageCount, new.pageCount) && old.page($0.key, on: paper) == new.page($0.key, on: paper) }
    }

    func use(_ paper: InkPaper, stretch: Double = 1) {
        if paper != self.paper {
            self.paper = paper
            images = [:]
            restart()
        }
        if stretch != self.stretch {
            self.stretch = stretch
            if let roll { lay(out: roll) }
        }
    }

    /// One walk with a painting of its own. Nil when it is no longer on the land.
    func scene(of walk: UUID) -> InkScene? {
        guard let land, let roll else { return nil }
        return InkScene(of: walk, in: roll, on: land, paper: paper)
    }

    func image(of scene: InkScene) async -> CGImage? { await studio.image(of: scene) }

    /// Called while scrolling, with the pages that can be seen. Whatever is under way is finished first, because a page thrown
    /// away with every step would leave the land bare for as long as the scrolling lasts.
    func show(_ pages: ClosedRange<Int>) {
        guard pages != shown || work == nil else { return }
        shown = pages
        let near = wanted
        images = images.filter { near.contains($0.key) }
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
            if let number = wanted.first(where: { images[$0] == nil && !failed.contains($0) }) {
                let image = await studio.image(of: land.page(number, on: paper), edition: edition)
                if Task.isCancelled { return }
                if let image, wanted.contains(number) { images[number] = image } else if image == nil { failed.insert(number) }
            } else if !hasLookedAtPhotos {
                // Whoever opens the Journal sees the land first, and then the flowers come up.
                guard let found = await studio.flowers(in: roll), !Task.isCancelled else { return }
                hasLookedAtPhotos = true
                if found != colors {
                    colors = found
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
