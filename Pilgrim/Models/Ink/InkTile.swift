import Foundation

/// The walk as a picture scroll outside the app: what one update shows. The widget draws it and decides nothing.
///
/// Every measure is on a picture 1000 wide and 431 high.
struct InkTile: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable { case home, water, tree, pines, lantern, gate, clearing }
    enum Figure: String, Codable, Sendable { case walking, standing, sitting, greeting }
    enum Visitor: String, Codable, CaseIterable, Sendable { case hare, fox, deer, crane }

    /// What there is in a scene besides the walker.
    struct Scene: Codable, Hashable, Sendable {
        var kind = Kind.home
        /// Where somebody spoke.
        var lights: [Int] = []
        var visitor: Visitor?
        /// How much of the clearing is hidden, from 1 to 0.
        var mist = 0.0
    }

    /// Where the red gate stands, and whoever has arrived.
    static let gate = 760

    /// Goes up with every update, and with every scene.
    var count = 0, turn = 0
    var scene = Scene()
    /// The one that leaves with this update, while another comes, and the one that lies ready beside it.
    var left: Scene?, coming = Scene()
    /// Where the walker's feet are, and where they were an update ago.
    var x = 290, from = 290
    var isRolling: Bool { left != nil }
    /// Which scene must have been seen before this update for the scroll to roll. It is the same in both of them, and another one if
    /// updates between them were never shown.
    var follows: Int { isRolling ? turn - 1 : turn }
    var figure = Figure.standing
    var light = InkHomeLight.day
    /// The scroll rolls the other way, to the house.
    var isBack = false

    /// How far down the trail is: even, and in the first scene from the door down to it.
    static func trail(at x: Double, _ kind: Kind) -> Double {
        let even = 352 + sin(x * 0.0063) * 9 * sin(x * .pi / 1000)
        guard kind == .home else { return even }
        let part = min(1, max(0, (x - 205) / 215))
        return 312 + (even - 312) * part * part * (3 - 2 * part)
    }
}
