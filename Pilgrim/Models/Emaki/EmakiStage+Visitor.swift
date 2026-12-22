import CoreGraphics
import Foundation

extension EmakiStage {
    /// The month's one animal: in the air, or standing where this scene has open ground.
    func paintVisitor(_ visitor: EmakiVisitor, in scene: EmakiSceneKind) {
        let side: Double = moon.x < 0.5 ? 1 : -1
        let flight: (height: Double, level: Double)? = switch visitor {
        case .goose: (190, horizon * 0.62)
        case .kite: (150, horizon * 0.62)
        case .dragonfly: (120, min(0.66, horizon + 0.16))
        default: nil
        }
        if let flight {
            paintAnimal(
                visitor.animal, x: EmakiCanvas.w * (0.5 + side * 0.2), y: EmakiCanvas.h * flight.level,
                height: flight.height, facing: -side)
            return
        }
        let spot = perch(in: scene), distant = scene == .meadow ? 0.55 : 1
        // It looks toward the walker.
        paintAnimal(
            visitor.animal, x: spot.x, y: spot.y, height: Self.standingHeight(visitor) * distant,
            facing: spot.x < (pilgrim?.x ?? 0) ? 1 : -1)
    }

    private static func standingHeight(_ visitor: EmakiVisitor) -> Double {
        switch visitor {
        case .crane: 150
        case .deer: 135
        case .goat: 125
        case .hare, .frog: 84
        case .crow: 80
        case .turtle: 62
        default: 100
        }
    }

    /// In the rain this also paints the bank it sits on.
    private func perch(in scene: EmakiSceneKind) -> CGPoint {
        let walker = (pilgrim?.x ?? EmakiCanvas.w / 2) / EmakiCanvas.w, inward: Double = walker < 0.5 ? 1 : -1
        let spot: (x: Double, y: Double) = switch scene {
        case .range: (across(0.24), 0.955)
        case .lakes: (across(-0.06), 0.985)
        case .river: (walker + inward * 0.58, 0.965)
        case .lanterns: (walker - inward * 0.1, 0.985)
        case .tree: (across(0.29), 0.782)
        case .still: (across(0.34), 0.902)
        case .reeds: (across(0.2), 0.955)
        case .rain: (across(0.33), 0.966)
        case .snow: (across(-0.22), 0.885)
        case .meadow: (across(-0.3), 0.445)
        case .gates: (across(-0.13), 0.955)
        case .flock: (walker - inward * 0.1, 0.916)
        }
        if scene == .rain {
            canvas.paintRidge(EmakiRidge(
                x: spot.x * EmakiCanvas.w, width: EmakiCanvas.w * 0.3, height: 40, base: EmakiCanvas.h * 0.985, seed: 5, tone: 1.2,
                pigment: ground.land, foot: ground.land, sharp: 0.1, mist: 0.3))
        }
        return CGPoint(EmakiMath.clamp(spot.x, 0.1, 0.9) * EmakiCanvas.w, spot.y * EmakiCanvas.h)
    }
}
