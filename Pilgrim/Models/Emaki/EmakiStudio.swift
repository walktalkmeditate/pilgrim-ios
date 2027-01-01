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
        var here: @Sendable (Set<String>) -> Set<String> = { EmakiPhotoLibrary.here($0) }
        var paint: @Sendable (EmakiComposition) -> EmakiPainting?
        var paintPage: @Sendable (InkPage) -> CGImage? = { InkPainter.paint($0) }
        var paintScene: @Sendable (InkScene, _ isBare: Bool) -> CGImage? = { InkPainter.paint($0, isBare: $1) }
        var paintToday: @Sendable (InkToday, Int) -> CGImage? = { InkPainter.paint($0, window: $1) }
        var paintSitting: @Sendable (InkSitting) -> CGImage? = { InkPainter.paint($0) }
        var paintHome: @Sendable (InkHomeScene) -> CGImage? = { InkPainter.paint($0) }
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
    /// Routes never change, so each is read from the database once, and then kept. Nil until what was kept is looked up.
    private var known: [UUID: EmakiWalk]?
    /// The walks whose routes are kept, and when they ended.
    private var kept: [UUID: Date] = [:]
    private var isReading = false, waiting: [CheckedContinuation<Void, Never>] = []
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

    private var isWanted: @Sendable () -> Bool { isWanted(evenResting: false) }

    private func isWanted(evenResting: Bool) -> @Sendable () -> Bool {
        { [resting] in !Task.isCancelled && (evenResting || !resting.withLock { $0 }) }
    }

    /// Reads the walks as they are now and decides every moon. One reading at a time, and the next one knows what this one has read.
    ///
    /// `evenResting` is for somebody who sits down during a walk.
    func open(now: Date = Date(), evenResting: Bool = false) async throws -> EmakiRoll {
        if isReading { await withCheckedContinuation { waiting.append($0) } } else { isReading = true }
        defer { if waiting.isEmpty { isReading = false } else { waiting.removeFirst().resume() } }
        return try await EmakiWork.$asking.withValue(.init(isWanted: isWanted(evenResting: evenResting))) {
            while true {
                try EmakiWork.check()
                let edition = shelf.edition
                if edition != knownEdition { (known, kept, knownEdition) = ([:], [:], edition) }
                let known = lookUp()
                let read = OSAllocatedUnfairLock(initialState: known), walks: [EmakiWalk]
                do {
                    walks = try await sources.walks(sources.archived(), known) { walk in read.withLock { $0[walk.id] = walk } }
                } catch {
                    if edition == shelf.edition { remember(read.withLock { $0 }, edition: edition) }
                    throw error
                }
                // A walk was archived or deleted in the meantime, and may be in here as it was before.
                guard edition == shelf.edition else { continue }
                remember(Dictionary(walks.map { ($0.id, $0) }) { first, _ in first }, edition: edition)
                let ledger = shelf.ledger(), book = EmakiBook(walks, ledger: ledger, wishes: sources.wishes(), now: now)
                if book.ledger != ledger { shelf.keep(book.ledger, edition: edition) }
                return EmakiRoll(
                    book: book, edition: edition, shared: Set(walks.map(\.id).filter(sources.isShared)), colors: shelf.colors())
            }
        }
    }

    private func lookUp() -> [UUID: EmakiWalk] {
        if let known { return known }
        let routes = shelf.routes()
        (known, kept) = (routes, routes.mapValues(\.end))
        return routes
    }

    private func remember(_ walks: [UUID: EmakiWalk], edition: Int) {
        known = walks
        let whole = walks.filter { !$0.value.isReleased }, ends = whole.mapValues(\.end)
        guard ends != kept else { return }
        shelf.keep(routes: Array(whole.values), edition: edition)
        kept = ends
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

    /// The colors of photos that were looked at before and can still be seen.
    func knownColors() -> [String: [[Double]]] {
        let colors = shelf.colors(), here = sources.here(Set(colors.keys))
        return colors.filter { here.contains($0.key) }
    }

    /// Nil when it is no longer wanted. It is not kept: it takes a moment, and only one is ever looked at.
    func image(of scene: InkScene, isBare: Bool = false) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? sources.paintScene(scene, isBare) : nil }
    }

    /// Where somebody sits during a walk, with the walker and the moon on the water. The one thing the studio gets up for while it rests.
    func image(of sitting: InkSitting) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted(evenResting: true))) { EmakiWork.isWanted() ? sources.paintSitting(sitting) : nil }
    }

    func figures(for sitting: InkSitting) -> (walker: CGImage, moon: CGImage)? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted(evenResting: true))) {
            guard let walker = InkWalker.paint(on: sitting.paper, isNight: sitting.land.night > 0.5)?.last, let moon = InkPainter.reflection() else { return nil }
            return (walker, moon)
        }
    }

    /// One window of Path. Nil when it is no longer wanted. Only the first of them are kept, for the next start of the app.
    func image(of today: InkToday, window: Int) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? sources.paintToday(today, window) : nil }
    }

    func keep(_ today: EmakiShelf.Today, edition: Int) { shelf.keep(today, edition: edition) }

    func walker(on paper: InkPaper, isNight: Bool) -> [CGImage]? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? InkWalker.paint(on: paper, isNight: isNight) : nil }
    }

    func greeting(on paper: InkPaper, isNight: Bool) -> [CGImage]? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? InkWalker.paintGreeting(on: paper, isNight: isNight) : nil }
    }

    /// A page that is not kept, because it is seldom looked at. Nil when it is no longer wanted.
    func passingImage(of page: InkPage, edition: Int) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            guard EmakiWork.isWanted(), edition == shelf.edition, let image = sources.paintPage(page), edition == shelf.edition else { return nil }
            return image
        }
    }

    /// The land for the home screen, in one light. Nil when it is no longer wanted.
    func image(of home: InkHomeScene) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? sources.paintHome(home) : nil }
    }

    func mirror() -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? InkPainter.reflection() : nil }
    }

    func wholeMoon() -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? InkPainter.wholeMoon() : nil }
    }

    func lantern(isDark: Bool) -> CGImage? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) { EmakiWork.isWanted() ? InkFloatingLantern.paint(isDark: isDark) : nil }
    }

    /// Paints a page for later. False when there was nothing to do.
    func prepare(_ page: InkPage, edition: Int) -> Bool {
        guard let key = EmakiShelf.key(page), !shelf.hasPage(page, key: key) else { return false }
        return image(of: page, edition: edition) != nil
    }

    /// A walk's flowers have the colors of its first photo that is still there. Looking at photos nobody has looked at yet takes
    /// a while, so it is done a few at a time, and a painting somebody waits for goes in between. `next` is the walk to go on
    /// with, nil after the last. The whole is nil when it is no longer wanted.
    func flowers(in roll: EmakiRoll, from start: Int) -> (found: [String: [[Double]]], next: Int?)? {
        EmakiWork.$asking.withValue(.init(isWanted: isWanted)) {
            let before = shelf.colors(), walks = roll.book.walks
            var known = before, found: [String: [[Double]]] = [:], looked = 0, index = start
            defer { if known != before { shelf.keep(known, edition: roll.edition) } }
            while index < walks.count, looked < Self.photosAtOnce, index < start + 60 {
                guard EmakiWork.isWanted(), roll.edition == shelf.edition else { return nil }
                for photo in walks[index].isReleased ? [] : walks[index].photos where sources.presence(photo) == .here {
                    if known[photo] == nil {
                        looked += 1
                        known[photo] = sources.colors(photo)
                    }
                    guard let colors = known[photo] else { continue }
                    found[photo] = colors
                    break
                }
                index += 1
            }
            return (found, index < walks.count ? index : nil)
        }
    }

    static let photosAtOnce = 6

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
