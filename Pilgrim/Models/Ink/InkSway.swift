import Foundation

/// How the branch and the seal on its thread answer the hand. Angles in radians, distances in thousandths of the page's width.
struct InkSway: Equatable {
    private(set) var bend = 0.0
    private(set) var swing = 0.0
    private var bendSpeed = 0.0, swingSpeed = 0.0
    /// How fast the land goes by, smoothed, and what it moved since the last step.
    private var wind = 0.0, moved = 0.0

    private static let mostBend = 0.06, mostSwing = 0.24
    /// Turns in a second, and how soon each comes to rest.
    private static let branch = (pace: 2 * Double.pi * 0.9, rest: 0.16), thread = (pace: 2 * Double.pi * 0.65, rest: 0.11)

    var isStill: Bool {
        moved == 0 && abs(wind) < 1 && abs(bend) < 0.0006 && abs(swing) < 0.004 && abs(bendSpeed) < 0.004 && abs(swingSpeed) < 0.016
    }

    /// Positive when the land moves up.
    mutating func push(_ distance: Double) { moved += distance }

    mutating func breeze() {
        bendSpeed += 0.05
        swingSpeed += 0.3
    }

    mutating func step(_ seconds: Double) {
        guard seconds > 0 else { return }
        // A frame that comes very late counts as a short one.
        let time = min(seconds, 0.1), parts = max(1, Int((time * 240).rounded(.up))), part = time / Double(parts), speed = moved / seconds
        moved = 0
        for _ in 0..<parts {
            wind += (speed - wind) * (1 - exp(-part / 0.07))
            let pull = tanh(wind / 3600)
            bendSpeed += (Self.branch.pace * Self.branch.pace * (Self.mostBend * pull - bend) - 2 * Self.branch.rest * Self.branch.pace * bendSpeed) * part
            swingSpeed += (Self.thread.pace * Self.thread.pace * (Self.mostSwing * pull - swing)
                - 2 * Self.thread.rest * Self.thread.pace * swingSpeed) * part
            bend += bendSpeed * part
            swing += swingSpeed * part
        }
        if isStill { self = InkSway() }
    }
}
