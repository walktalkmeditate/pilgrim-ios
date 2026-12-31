import Foundation

/// The way between Path and the Journal. There is one number for all of it: how far the land has been moved up, on a page 1000
/// wide. Whether a finger moves it or a tab was touched makes no difference to anything here.
struct InkWay: Equatable, Sendable {
    let room: InkToday.Room
    /// The doorstep. Nobody goes on below it.
    let last: Double
    /// How far the land can be moved up.
    var end = Double.infinity

    static let duration = 1.0

    /// Where the Journal begins: one screen down.
    var journal: Double { room.foot }
    /// How far down the screen the walker is in the Journal.
    private var middle: Double { room.foot * 0.41 }

    /// Where the land has to be for the walker to stand at `y`, counted from the top of Path.
    func position(for y: Double) -> Double { max(journal, min(y - middle, end)) }

    /// Where on the land somebody looks, as far down the screen as the walker usually is.
    func looked(_ position: Double) -> Double { position + middle }

    /// Where the walker stands, counted from the top of Path. They set off slowly and reach their place on the Journal's screen just
    /// as the Journal does, so nothing changes speed there.
    func walker(at position: Double) -> Double {
        let there = journal + middle
        // Where the land ends the walker goes on alone, to the house.
        if position >= journal {
            let from = max(journal, end - 1300), alone = end > from ? EmakiMath.smoothstep(from, end, position) : 0
            return min(position + middle + alone * max(0, last - end - middle), last)
        }
        let way = there - room.stand
        return room.stand + way * pow(EmakiMath.clamp(position / journal), journal / way)
    }

    /// Nearer on Path, and smaller on the land.
    func walkerHeight(at position: Double) -> Double { EmakiMath.mix(165, 118, EmakiMath.clamp(position / journal)) }

    /// Quote and choices are gone after the first quarter, and back as early on the way home.
    func strength(at position: Double) -> Double { 1 - EmakiMath.smoothstep(0, 0.25, position / journal) }

    /// Where the land comes to rest when a finger lets go at `position` and it would run on to `target`. Between the two places
    /// there is none to stop, and a throw through the Journal ends at its top.
    func rest(_ target: Double, from position: Double) -> Double {
        if position >= journal { return max(target, journal) }
        if target >= journal { return target }
        return target < journal / 2 ? 0 : journal
    }

    /// From far down there is no long ride home.
    func isRide(from position: Double) -> Bool { position <= journal * 1.5 }

    /// Sets off gently and arrives gently.
    static func eased(_ time: Double) -> Double {
        let t = EmakiMath.clamp(time)
        return t * t * t * (t * (6 * t - 15) + 10)
    }
}
