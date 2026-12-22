import Combine
import Foundation
import Observation

/// What a screen of the Emaki shows. Keeps the painting in front and one on each side, because each takes six megabytes.
@MainActor @Observable
final class EmakiUnrolling {
    enum State: Equatable { case opening, open, empty, failed }

    private(set) var state = State.opening
    private(set) var roll: EmakiRoll?
    private(set) var paintings: [Int: EmakiPainting] = [:]
    /// Goes up when a walk was archived or deleted elsewhere. Whoever shows a painting asks for it again.
    private(set) var renewals = 0
    /// Working one out looks at the sky of a whole month, too slow to repeat whenever a screen is drawn.
    @ObservationIgnored private var descriptions: [Int: String] = [:]
    @ObservationIgnored private var forgetting: AnyCancellable?
    private let studio: EmakiStudio

    init(studio: EmakiStudio = .shared) {
        self.studio = studio
        forgetting = NotificationCenter.default.publisher(for: EmakiShelf.forgot, object: studio.shelf)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.letGo() } }
    }

    private func letGo() {
        paintings = [:]
        renewals += 1
    }

    /// The roll was read before something was forgotten, and nothing can be painted from it any more.
    var isStale: Bool { roll.map { $0.edition != studio.shelf.edition } ?? false }

    /// Newest first.
    var leaves: [EmakiBook.Leaf] { roll?.book.leaves.reversed() ?? [] }

    /// This moon, or the newest when the scroll no longer has it.
    func present(_ moon: Int?) -> Int? { moon.flatMap { roll?.leaf(of: $0)?.moon } ?? leaves.first?.moon }

    func description(of leaf: EmakiBook.Leaf) -> String {
        guard let roll else { return EmakiWords.name(of: leaf.moon) }
        if let known = descriptions[leaf.moon] { return known }
        let description = EmakiWords.description(of: roll.book.composition(of: leaf) { _ in nil })
        descriptions[leaf.moon] = description
        return description
    }

    func open(now: Date = Date()) async {
        do {
            let opened = try await studio.open(now: now)
            (roll, descriptions) = (opened, [:])
            state = opened.book.leaves.isEmpty ? .empty : .open
        } catch is CancellationError {
        } catch {
            print("[Emaki] Could not read the walks: \(error)")
            state = .failed
        }
    }

    /// The moon in front first, then the older one, which is where a walker is heading, then the newer.
    func show(_ moon: Int) async {
        if isStale { await open() }
        let near = [moon, moon - 1, moon + 1]
        paintings = paintings.filter { near.contains($0.key) }
        for moon in near where paintings[moon] == nil {
            await paint(moon)
            if Task.isCancelled { return }
        }
    }

    /// For a page of its own, which cannot count on the scroll beneath it to go on painting.
    func look(at moon: Int) async {
        if isStale { await open() }
        if paintings[moon] == nil { await paint(moon) }
    }

    func paint(_ moon: Int) async {
        guard let roll, let leaf = roll.leaf(of: moon) else { return }
        let painting = await studio.painting(of: leaf, in: roll)
        if let painting, !Task.isCancelled, !isStale { paintings[moon] = painting }
    }

    /// Written where archiving a walk also deletes it.
    func picture(of moon: Int) async -> URL? {
        guard let roll, let leaf = roll.leaf(of: moon), let painting = paintings[moon] else { return nil }
        let shelf = studio.shelf, name = EmakiWords.name(of: moon), edition = roll.edition
        return await Task.detached(priority: .userInitiated) {
            EmakiPrint.image(of: painting, name: name, isFinished: leaf.isFinished).pngData()
                .flatMap { shelf.share($0, named: name, edition: edition) }
        }.value
    }
}
