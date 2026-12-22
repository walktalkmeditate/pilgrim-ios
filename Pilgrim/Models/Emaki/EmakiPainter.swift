import CoreGraphics
import Foundation

struct EmakiPainting {
    let image: CGImage
    let owners: EmakiOwnerMap
}

/// Turns one moon's values into a picture. Slow enough that callers must
/// stay off the main thread.
enum EmakiPainter {
    /// Raise this with any change that alters a painting. Finished moons remember the brush they were painted with.
    static let brush = 1

    /// Core Graphics smooths edges a little differently when several sheets are drawn on at once,
    /// and the same walks must always give the same picture.
    private static let oneAtATime = NSLock()

    static func paint(_ composition: EmakiComposition) -> CGImage? { painting(composition)?.image }

    /// Nil when a value in the composition cannot be painted, or when the painting stops being wanted.
    static func painting(_ composition: EmakiComposition) -> EmakiPainting? {
        guard let month = composition.month.prepared() else { return nil }
        return oneAtATime.withLock { painting(of: month, as: composition.scene) }
    }

    private static func painting(of month: EmakiMonth, as scene: EmakiSceneKind) -> EmakiPainting? {
        if month.rule == .noWalks { return emptyMoon(month).flatMap(finished) }
        let stage: EmakiStage?
        switch scene {
        case .range: stage = range(month)
        case .lakes: stage = lakes(month)
        case .river: stage = river(month)
        case .tree: stage = tree(month)
        case .still: stage = still(month)
        case .lanterns: stage = lanterns(month)
        case .flock: stage = flock(month)
        case .reeds: stage = reeds(month)
        case .rain: stage = rain(month)
        case .snow: stage = snow(month)
        case .meadow: stage = meadow(month)
        case .gates: stage = gates(month)
        }
        if let visitor = month.visitor {
            stage?.owned(by: month.walks.first { $0.index == month.visitorWalk }) { stage?.paintVisitor(visitor, in: scene) }
        }
        if let rule = month.rule, rule != .noWalks { stage?.finish(rule) }
        return stage.flatMap(finished)
    }

    private static func finished(_ stage: EmakiStage) -> EmakiPainting? {
        stage.canvas.image().map { EmakiPainting(image: $0, owners: stage.canvas.owners) }
    }

    /// No walks at all: bare paper, sky and moon.
    private static func emptyMoon(_ month: EmakiMonth) -> EmakiStage? {
        EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.62, skyReach: 0.56, glowHeight: 0.5, moonX: month.id % 2 == 0 ? 0.36 : 0.64, moonY: 0.3, moonRadius: 0.135))
    }
}
