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
    @ObservationIgnored private var roll: EmakiRoll?
    @ObservationIgnored private var shown = 0...0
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
        Task { await open() }
    }

    func open(now: Date = Date()) async {
        do {
            lay(out: try await studio.open(now: now))
        } catch is CancellationError {
        } catch {
            print("[Ink] Could not read the walks: \(error)")
            state = .failed
        }
    }

    private func lay(out roll: EmakiRoll) {
        let opened = InkLand(roll.book, stretch: stretch)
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

    /// Called while scrolling, with the pages that can be seen.
    func show(_ pages: ClosedRange<Int>) {
        guard pages != shown || work == nil else { return }
        shown = pages
        let near = wanted
        images = images.filter { near.contains($0.key) }
        restart()
    }

    func rest() {
        work?.cancel()
        work = nil
    }

    private var wanted: [Int] {
        guard let land, land.pageCount > 0 else { return [] }
        let last = land.pageCount - 1, middle = (shown.lowerBound + shown.upperBound) / 2
        let near = max(0, shown.lowerBound - Self.margin)...min(last, max(0, shown.upperBound + Self.margin))
        return near.sorted { (shown.contains($0) ? 0 : 1, abs($0 - middle), $0) < (shown.contains($1) ? 0 : 1, abs($1 - middle), $1) }
    }

    private func restart() {
        work?.cancel()
        work = Task { [weak self] in await self?.paint() }
    }

    private func paint() async {
        guard let land, let roll else { return }
        let paper = paper, edition = roll.edition
        for number in wanted where images[number] == nil {
            let image = await studio.image(of: land.page(number, on: paper), edition: edition)
            if Task.isCancelled { return }
            images[number] = image
        }
        // Newest first, because that is where the Journal opens.
        for number in (0..<land.pageCount).reversed() {
            _ = await studio.prepare(land.page(number, on: paper), edition: edition)
            if Task.isCancelled { return }
        }
    }
}
