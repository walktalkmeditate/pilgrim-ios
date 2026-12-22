import Foundation

/// What was decided when each moon ended, so that archiving a walk later never turns its painting into a different one.
/// Holds no route, place, date or text.
struct EmakiLedger: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var scene: EmakiSceneKind
        var visitor: EmakiVisitor?
        /// More walks than this means some were imported since, and the moon is decided again.
        var walks: Int
        var brush: Int
        /// Height of the month's sun in whole degrees. With the date of a walk, an exact one would tell where it was.
        var sun = 0.0
        var isSouthern = false
        /// Accents there was no room for. What a walk earns later, such as a mark, may still come in.
        var leftOut: Set<EmakiAccent> = []
        /// Only for the scene of the great tree.
        var tree: EmakiTree?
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
