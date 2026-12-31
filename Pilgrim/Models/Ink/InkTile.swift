import Foundation

/// The walk as a picture scroll outside the app: what one update shows. The widget draws it and decides nothing.
///
/// Every measure is on a picture 1000 wide and 431 high.
struct InkTile: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable { case home, water, tree, pines, lantern, gate, clearing }
    enum Figure: String, Codable, Sendable { case walking, standing, sitting, greeting }
    enum Visitor: String, Codable, CaseIterable, Sendable { case hare, fox, deer, crane }

    /// Where the red gate stands, and whoever has arrived.
    static let gate = 760

    /// Goes up with every update, and with every scene.
    var count = 0, turn = 0
    var kind = Kind.home
    /// Where the walker's feet are.
    var x = 290
    var figure = Figure.standing
    var light = InkHomeLight.day
    /// Where they spoke in this scene.
    var lights: [Int] = []
    var visitor: Visitor?
    /// How much of the clearing is hidden, from 1 to 0.
    var mist = 0.0
    /// The scroll rolls the other way.
    var isBack = false

    /// How far down the trail is: even, and in the first scene from the door down to it.
    static func trail(at x: Double, _ kind: Kind) -> Double {
        let even = 352 + sin(x * 0.0063) * 9 * sin(x * .pi / 1000)
        guard kind == .home else { return even }
        let part = min(1, max(0, (x - 205) / 215))
        return 312 + (even - 312) * part * part * (3 - 2 * part)
    }
}
