import Foundation

/// How much of each thing a moon holds, and which scene that calls for.
struct EmakiAmounts: Equatable, Sendable {
    /// In the order that breaks ties.
    private static let scenes: [EmakiSceneKind] = [
        .range, .lakes, .river, .lanterns, .tree, .still, .reeds, .rain, .snow, .meadow, .gates, .flock
    ]
    /// Less than this is not enough for the scene.
    private static let least: [EmakiSceneKind: Double] = [
        .range: 12, .lakes: 2, .river: 4, .lanterns: 0.35, .tree: 0.24, .still: 20,
        .reeds: 0.15, .rain: 0.25, .snow: 0.15, .meadow: 4, .gates: 1, .flock: 60
    ]

    private var amounts: [EmakiSceneKind: Double]

    /// Released walks raise mountains and hang lanterns. They cannot paint a flock or still water, so they do not call for them.
    init(_ walks: [EmakiWalk], suns: [Double]) {
        let kept = walks.filter { !$0.isReleased }, all = Double(max(1, walks.count)), count = Double(max(1, kept.count))
        func share(_ conditions: Set<WeatherCondition>) -> Double {
            Double(kept.count { $0.condition.map(conditions.contains) ?? false }) / count
        }
        let climb = kept.map(\.climb).max() ?? 0
        amounts = [
            .range: Double(walks.count - kept.count) * 0.6 + climb * 0.25,
            .lakes: Double(kept.count { $0.isLoop }),
            .river: kept.filter { $0.line != nil && !$0.isLoop }.map(\.km).reduce(0, +),
            .lanterns: Double(suns.count { $0 < EmakiAlmanac.night }) / all,
            .tree: 1 / (1 + Double(kept.count)),
            .still: kept.map(\.sitMinutes).reduce(0, +),
            .reeds: share([.wind]),
            .rain: share([.lightRain, .heavyRain, .thunderstorm]),
            .snow: share([.snow]),
            .meadow: Double(kept.map(\.photos.count).reduce(0, +)),
            .gates: Double(kept.count { $0.isHonor }),
            .flock: kept.map(\.talkMinutes).reduce(0, +)
        ]
    }

    /// - Parameters:
    ///   - earlier: The moons before this one that had walks.
    ///   - last: Their scenes, the newest at the end.
    func scene(after earlier: [EmakiAmounts], last: [EmakiSceneKind]) -> EmakiSceneKind {
        let recent = last.suffix(3).dropLast()
        var best = (scene: EmakiSceneKind.tree, score: 0.0), tree = 0.0
        for scene in Self.scenes where scene != last.last {
            let amount = amounts[scene] ?? 0, least = Self.least[scene] ?? 0
            guard amount >= least else { continue }
            // Two moons at the minimum steady the comparison while there is little history.
            let past = earlier.map { $0.amounts[scene] ?? 0 }.reduce(0, +)
            let score = amount * Double(earlier.count + 2) / (past + least * 2) * (recent.contains(scene) ? 0.8 : 1)
            if scene == .tree { tree = score } else if score > best.score { best = (scene, score) }
        }
        // The tree is for moons when nothing stands out.
        return best.score < 1 && tree >= best.score ? .tree : best.scene
    }
}

extension EmakiWalk {
    var isLoop: Bool { line.map { EmakiMonth.Walk.isLoop($0.route) } ?? false }
}
