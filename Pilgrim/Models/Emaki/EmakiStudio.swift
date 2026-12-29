import CoreGraphics
import Foundation
import os

/// The moons as they were when a screen opened.
struct EmakiRoll: Sendable {
    let book: EmakiBook
    /// See `EmakiShelf.edition`.
    let edition: Int
    /// Walks with a page that can still be opened.
    var shared: Set<UUID> = []
    /// Two colors for each photo that was looked at before.
    var colors: [String: [[Double]]] = [:]

    func leaf(of moon: Int) -> EmakiBook.Leaf? { book.leaves.first { $0.moon == moon } }

    /// The moon a walk belongs to, and which part of its painting is that walk's.
    func place(of walk: UUID) -> (leaf: EmakiBook.Leaf, owner: EmakiOwner)? {
        guard let index = book.walks.firstIndex(where: { $0.id == walk }),
              let leaf = book.leaves.first(where: { $0.range.contains(index) }) else { return nil }
        let people = book.people(of: leaf)
        if let kept = people.kept.firstIndex(where: { $0.id == walk }) { return (leaf, .walk(kept)) }
        return people.released.firstIndex { $0.id == walk }.map { (leaf, .released($0)) }
    }
}

/// Reads, decides and paints, one thing at a time and away from the main thread. Rests while a walk is on.
actor EmakiStudio {
    struct Sources: Sendable {
        /// Takes each walk as soon as its route is read.
        typealias Keep = @Sendable (EmakiWalk) -> Void

        var walks: @Sendable (_ archived: Set<String>, _ known: [UUID: EmakiWalk], _ keep: @escaping Keep) async throws -> [EmakiWalk]
        var archived: @Sendable () -> Set<String>
        var wishes: @Sendable () -> EmakiWishes
        var presence: @Sendable (String) -> EmakiPhotoLibrary.Presence
        var colors: @Sendable (String) -> [[Double]]?
        var paint: @Sendable (EmakiComposition) -> EmakiPainting?
        var paintPage: @Sendable (InkPage) -> CGImage? = { InkPainter.paint($0) }
        var paintScene: @Sendable (InkScene) -> CGImage? = { InkPainter.paint($0) }
        var isShared: @Sendable (UUID) -> Bool = { ShareService.cachedShare(for: $0).map { !$0.isExpired } ?? false }

        static let standard = Sources(
            walks: { try await EmakiReader.walks(in: DataManager.dataStack, archived: $0, known: $1, keep: $2) },
            archived: { Set(UserPreferences.archivedWalkRegistry.value.keys) },
            wishes: {
                let zodiac = ZodiacSystem(rawValue: UserPreferences.zodiacSystem.value) ?? .tropical
                return EmakiWishes(zodiac: UserPreferences.celestialAwarenessEnabled.value ? zodiac : nil, hemisphere: .current)
            },
            presence: { EmakiPhotoLibrary.presence(of: $0) },
            colors: { EmakiPhotoLibrary.colors(of: $0) },
            paint: { EmakiPainter.painting($0) })
    }

    static let shared = EmakiStudio(shelf: .standard, sources: .standard)

    let shelf: EmakiShelf
    private let sources: Sources
    /// Routes never change, so each is read from the database once.
    private var known: [UUID: EmakiWalk] = [:]
    private var knownEdition = 0
    private let resting = OSAllocatedUnfairLock(initialState: false)
    /// Painting takes too long for the threads that all tasks share.
    private let queue = DispatchSerialQueue(label: "org.walktalkmeditate.pilgrim.emaki", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    init(shelf: EmakiShelf, sources: Sources) {
        self.shelf = shelf
        self.sources = sources
    }

    /// While a walk is on nothing begins, and what was under way stops.
    nonisolated var isResting: Bool {
        get { resting.withLock { $0 } }
        set { resting.withLock { $0 = newValue } }
    }

    private var isWanted: @Sendable () -> Bool {
        { [resting] in !Task.isCancelled && !resting.withLock { $0 } }
    }

    /// Reads the walks as they are now and decides every moon.
    func open(now: Date = Date()) async throws -> EmakiRoll {
        try await EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            while true {
                try EmakiWork.check()
                let edition = shelf.edition
                if edition != knownEdition { (known, knownEdition) = ([:], edition) }
                let read = OSAllocatedUnfairLock(initialState: known), walks: [EmakiWalk]
                do {
                    walks = try await sources.walks(sources.archived(), known) { walk in read.withLock { $0[walk.id] = walk } }
                } catch {
                    if edition == shelf.edition { known = read.withLock { $0 } }
                    throw error
                }
                // A walk was archived or deleted in the meantime, and may be in here as it was before.
                guard edition == shelf.edition else { continue }
                known = Dictionary(walks.map { ($0.id, $0) }) { first, _ in first }
                let ledger = shelf.ledger(), book = EmakiBook(walks, ledger: ledger, wishes: sources.wishes(), now: now)
                if book.ledger != ledger { shelf.keep(book.ledger, edition: edition) }
                return EmakiRoll(
                    book: book, edition: edition, shared: Set(walks.map(\.id).filter(sources.isShared)), colors: shelf.colors())
            }
        }
    }

    /// Nil when it cannot be painted, or is no longer wanted.
    func painting(of leaf: EmakiBook.Leaf, in roll: EmakiRoll) -> EmakiPainting? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            guard EmakiWork.isWanted(), roll.edition == shelf.edition else { return nil }
            let composition = roll.book.composition(of: leaf, colors: colors(of: leaf, in: roll))
            guard let key = EmakiShelf.key(composition, brush: leaf.decided.brush) else { return nil }
            var painting = shelf.painting(of: leaf.moon, key: key)
            if painting == nil {
                painting = sources.paint(composition)
                if let painting { shelf.keep(painting, of: leaf.moon, key: key, edition: roll.edition) }
            }
            // A walk may have been archived in the meantime, and this would still show its route.
            return roll.edition == shelf.edition ? painting : nil
        }
    }

    /// Nil when it cannot be painted, or is no longer wanted.
    func image(of page: InkPage, edition: Int) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            guard EmakiWork.isWanted(), edition == shelf.edition, let key = EmakiShelf.key(page) else { return nil }
            var image = shelf.image(of: page, key: key)
            if image == nil {
                image = sources.paintPage(page)
                if let image { shelf.keep(image, of: page, key: key, edition: edition) }
            }
            return edition == shelf.edition ? image : nil
        }
    }

    /// Nil when it is no longer wanted. It is not kept: it takes a moment, and only one is ever looked at.
    func image(of scene: InkScene) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? sources.paintScene(scene) : nil }
    }

    /// Paints a page for later. False when there was nothing to do.
    func prepare(_ page: InkPage, edition: Int) -> Bool {
        guard let key = EmakiShelf.key(page), !shelf.hasPage(page, key: key) else { return false }
        return image(of: page, edition: edition) != nil
    }

    /// Two colors for the first photo of each walk that is still there, for its flowers. Looks at photos nobody has looked at
    /// yet, which takes a while. Nil when it was not wanted to the end.
    func flowers(in roll: EmakiRoll) -> [String: [[Double]]]? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            var known = shelf.colors(), found: [String: [[Double]]] = [:]
            for photo in roll.book.walks.lazy.filter({ !$0.isReleased }).compactMap(\.photos.first) {
                guard EmakiWork.isWanted(), roll.edition == shelf.edition else { return nil }
                guard sources.presence(photo) == .here else { continue }
                if known[photo] == nil { known[photo] = sources.colors(photo) }
                found[photo] = known[photo]
            }
            if known != shelf.colors() { shelf.keep(known, edition: roll.edition) }
            return found
        }
    }

    private func colors(of leaf: EmakiBook.Leaf, in roll: EmakiRoll) -> (String) -> [[Double]]? {
        let presence = Dictionary(
            roll.book.people(of: leaf).kept.flatMap(\.photos).map { ($0, sources.presence($0)) }, uniquingKeysWith: { first, _ in first })
        let photos = presence.filter { $0.value == .here }.keys, deleted = presence.filter { $0.value == .deleted }.keys
        let before = shelf.colors(), everywhere = Set(roll.book.walks.flatMap(\.photos))
        var colors = before.filter { everywhere.contains($0.key) && !deleted.contains($0.key) }
        for photo in photos where colors[photo] == nil { colors[photo] = sources.colors(photo) }
        if colors != before { shelf.keep(colors, edition: roll.edition) }
        let found = colors.filter { photos.contains($0.key) }
        return { found[$0] }
    }
}
