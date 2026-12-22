import Foundation

/// What was decided when each moon ended, so that archiving a walk later never turns its painting into a different one.
/// Holds no route, place, date or text.
struct EmakiLedger: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        struct Seat: Codable, Equatable, Sendable {
            let id: UUID
            /// It was after dark there.
            let isDark: Bool
            /// Lakes are numbered from far to near. Nil when it was archived before the moon ended.
            let place: Int?
        }

        var scene: EmakiSceneKind
        var visitor: EmakiVisitor?
        /// The walk it came for.
        var visitorWalk: UUID?
        /// In order of time. A walk that is not here was imported since, and the moon is decided again.
        var walks: [Seat]
        var brush: Int
        /// Height of the month's sun in whole degrees. With the date of a walk, an exact one would tell where it was.
        var sun = 0.0
        var isSouthern = false
        /// Accents there was no room for. What a walk earns later, such as a mark, may still come in.
        var leftOut: Set<EmakiAccent> = []
        /// Only for the scene of the great tree.
        var tree: EmakiTree?
        var rule: EmakiRule?
        var meteors = false
        /// The place walked most until then, by its number here, and how often.
        var home: Int?
        var visits = 0

        /// Whether every one of these walks was here when the moon was decided.
        func seats(all present: ArraySlice<EmakiWalk>) -> Bool {
            let seats = Dictionary(walks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return present.allSatisfy { walk in seats[walk.id].map { walk.isReleased || $0.place != nil } ?? false }
        }
    }

    /// By lunation index.
    private(set) var entries: [Int: Entry] = [:]

    subscript(moon: Int) -> Entry? {
        get { entries[moon] }
        set { entries[moon] = newValue }
    }
}

/// Keeps the ledger on disk. A missing or damaged file is the same as an empty one: the moons are decided again.
struct EmakiLedgerFile: Sendable {
    let url: URL

    static let standard = EmakiLedgerFile(url: URL.applicationSupportDirectory.appending(path: "emaki-ledger.json"))

    func read() -> EmakiLedger {
        guard let data = try? Data(contentsOf: url) else { return EmakiLedger() }
        return (try? JSONDecoder().decode(EmakiLedger.self, from: data)) ?? EmakiLedger()
    }

    func write(_ ledger: EmakiLedger) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
    }

    func delete() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
