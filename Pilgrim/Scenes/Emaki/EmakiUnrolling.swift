import Foundation
import Observation

/// What a screen of the Emaki shows. Keeps the painting in front and one on each side, because each takes six megabytes.
@MainActor @Observable
final class EmakiUnrolling {
    enum State: Equatable { case opening, open, empty, failed }

    private(set) var state = State.opening
    private(set) var roll: EmakiRoll?
    private(set) var paintings: [Int: EmakiPainting] = [:]
    /// Working one out looks at the sky of a whole month, too slow to repeat whenever a screen is drawn.
    @ObservationIgnored private var descriptions: [Int: String] = [:]
    private let studio: EmakiStudio

    init(studio: EmakiStudio = .shared) { self.studio = studio }

    /// Newest first.
    var leaves: [EmakiBook.Leaf] { roll?.book.leaves.reversed() ?? [] }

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
        let near = [moon, moon - 1, moon + 1]
        paintings = paintings.filter { near.contains($0.key) }
        for moon in near where paintings[moon] == nil {
            await paint(moon)
            if Task.isCancelled { return }
        }
    }

    func paint(_ moon: Int) async {
        guard let roll, let leaf = roll.leaf(of: moon) else { return }
        let painting = await studio.painting(of: leaf, in: roll)
        if let painting, !Task.isCancelled { paintings[moon] = painting }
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
