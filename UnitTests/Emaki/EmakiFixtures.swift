import Foundation
@testable import Pilgrim

/// Read from the source tree through `#filePath`, like `PilgrimageFixtures`,
/// because `scripts/xcode-add.rb` registers sources and not resources.
enum EmakiFixtures {
    static var directory: URL {
        #if targetEnvironment(simulator)
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Emaki", isDirectory: true)
        #else
        // A phone cannot see the source tree. `EmakiSpeedTests` says how the file gets there.
        FileManager.default.temporaryDirectory
        #endif
    }

    static func probes() throws -> [String: [[String: Any]]] {
        let data = try Data(contentsOf: directory.appendingPathComponent("probes.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] ?? [:]
    }

    private static func file() throws -> [String: Any] {
        let data = try Data(contentsOf: directory.appendingPathComponent("fixtures.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private static func cases() throws -> [[String: Any]] { try file()["cases"] as? [[String: Any]] ?? [] }

    static func names() throws -> [String] { try cases().compactMap { $0["name"] as? String } }

    static func composition(_ name: String) throws -> EmakiComposition {
        struct Missing: Error { let name: String }
        let months = try file()["months"] as? [String: [String: Any]] ?? [:]
        guard let entry = try cases().first(where: { $0["name"] as? String == name }),
              let key = entry["month"] as? String, var month = months[key] else { throw Missing(name: name) }
        month.merge(entry["set"] as? [String: Any] ?? [:]) { _, new in new }
        var walks = month["walks"] as? [[String: Any]] ?? []
        for (index, changes) in entry["walks"] as? [String: [String: Any]] ?? [:] {
            guard let index = Int(index), walks.indices.contains(index) else { throw Missing(name: name) }
            walks[index].merge(changes) { _, new in new }
        }
        month["walks"] = walks
        let data = try JSONSerialization.data(withJSONObject: ["scene": entry["scene"] ?? "", "month": month])
        return try JSONDecoder().decode(EmakiComposition.self, from: data)
    }
}
