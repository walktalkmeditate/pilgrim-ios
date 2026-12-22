import Foundation

/// The things a painting may hold only three of.
enum EmakiAccent: String, CaseIterable, Codable, Sendable {
    case visitor, gold, redTree, blossom, gate, flock, meteors

    static let most = 3

    /// What a scene is made of does not count.
    static func due(in month: EmakiMonth, scene: EmakiSceneKind) -> Set<EmakiAccent> {
        var due: Set<EmakiAccent> = []
        if month.visitor != nil { due.insert(.visitor) }
        if month.meteors { due.insert(.meteors) }
        for walk in month.walks {
            if walk.mark == .extraordinary { due.insert(.gold) }
            if walk.mark == .transformative { due.insert(.redTree) }
            if walk.seekArrivals > 0 { due.insert(.blossom) }
            if walk.honorArrival, scene != .gates { due.insert(.gate) }
            if walk.talkMinutes > 30, scene != .flock { due.insert(.flock) }
        }
        return due
    }

    /// Keeps the three that were due in the fewest moons so far.
    static func kept(_ due: Set<EmakiAccent>, seen: [EmakiAccent: Int]) -> Set<EmakiAccent> {
        let rarest = allCases.filter(due.contains).enumerated().sorted {
            (seen[$0.element] ?? 0, $0.offset) < (seen[$1.element] ?? 0, $1.offset)
        }
        return Set(rarest.prefix(most).map(\.element))
    }
}

extension EmakiMonth {
    func without(_ accents: Set<EmakiAccent>) -> EmakiMonth {
        var month = self
        if accents.contains(.visitor) { month.visitor = nil }
        if accents.contains(.meteors) { month.meteors = false }
        for index in month.walks.indices {
            if accents.contains(.gold), walks[index].mark == .extraordinary { month.walks[index].mark = nil }
            if accents.contains(.redTree), walks[index].mark == .transformative { month.walks[index].mark = nil }
            if accents.contains(.blossom) { month.walks[index].seekArrivals = 0 }
            if accents.contains(.gate) { month.walks[index].honorArrival = false }
            // Up to 30 minutes stays a few birds.
            if accents.contains(.flock) { month.walks[index].talkMinutes = min(30, walks[index].talkMinutes) }
        }
        return month
    }
}
