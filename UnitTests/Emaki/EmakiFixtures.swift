import Foundation
@testable import Pilgrim

/// Read from the source tree through `#filePath`, like `PilgrimageFixtures`,
/// because `scripts/xcode-add.rb` registers sources and not resources.
enum EmakiFixtures {
    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Emaki", isDirectory: true)
    }

    static func probes() throws -> [String: [[String: Any]]] {
        let data = try Data(contentsOf: directory.appendingPathComponent("probes.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] ?? [:]
    }
}
