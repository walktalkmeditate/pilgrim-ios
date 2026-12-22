import Foundation
@testable import Pilgrim

/// A shelf in a folder of its own.
final class EmakiSampleShelf: Sendable {
    let shelf: EmakiShelf
    private let folder = URL.temporaryDirectory.appending(path: "emaki-\(UUID().uuidString)")

    init() {
        shelf = EmakiShelf(folder: folder.appending(path: "pictures"), ledgerFile: EmakiLedgerFile(url: folder.appending(path: "ledger.json")))
    }

    func clean() { try? FileManager.default.removeItem(at: folder) }

    /// File names, each beginning with its moon.
    var pictures: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: shelf.folder.path)) ?? []).filter { $0.contains("_") }.sorted() }
}
