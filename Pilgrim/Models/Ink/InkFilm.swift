import Foundation

/// The walker's way up through the picture of a year, from its first moon to its last. Everything comes from the time alone, so
/// the screen and the file show the same.
struct InkFilm: Equatable, Sendable {
    static let wide = 1080, tall = 1920, rate = 30

    struct Moment: Equatable {
        /// What is seen of the picture: its left and lower edge, and how much of it. All on a page 1000 wide.
        var left, bottom, width, height: Double
        /// Where the walker stands, and which of their pictures.
        var x, up: Double
        var figure: Int
        var isTurned: Bool
        /// How clear the year is written at the beginning, and in the mist at the end.
        var opening, closing: Double
        /// The season's day where the walker is.
        var day: Double
    }

    let height: Double
    /// Where the way begins and ends.
    let from, to: Double
    let seconds: Double
    private let moons: [(foot: Double, day: Double)]
    private let passes: [InkPage.Pass]

    static func == (a: Self, b: Self) -> Bool { a.height == b.height && a.from == b.from && a.moons.map(\.day) == b.moons.map(\.day) }

    /// A whole year takes about half a minute, and nobody waits less than for a short song's first lines.
    init(_ year: InkYear) {
        height = year.height
        moons = year.moons.indices.map { (year.foot(of: $0), year.moons[$0].dayOfYear) }
        passes = year.passes
        from = max(90, (moons.first?.foot ?? 0) - 40)
        to = height - 480
        seconds = min(31, max(12, 5.5 + 2 * Double(moons.count)))
    }

    /// Before the walker sets out, and after they have come.
    private static let before = 2.0, after = 4.2

    /// Sets off gently and arrives gently, and is even in between.
    static func eased(_ part: Double) -> Double {
        let k = EmakiMath.clamp(part), soft = 0.08
        let way = k < soft ? k * k / (2 * soft) : (k > 1 - soft ? 1 - soft - (1 - k) * (1 - k) / (2 * soft) : k - soft / 2)
        return way / (1 - soft)
    }

    func at(_ time: Double) -> Moment {
        let way = Self.eased((time - Self.before) / (seconds - Self.before - Self.after)), up = EmakiMath.mix(from, to, way), gone = up - from
        let x = InkPage.trail(at: up, passes), slope = InkPage.trail(at: up + 8, passes) - InkPage.trail(at: up - 8, passes)
        // A short year is not as tall as a phone, and is seen from nearer.
        let tall = min(height, 1000 * Double(Self.tall) / Double(Self.wide)), wide = tall * Double(Self.wide) / Double(Self.tall)
        let greeting = EmakiMath.clamp((time - (seconds - 3.4)) * 1.4)
        let figure = greeting > 0 ? InkWalker.steps + InkWalker.seats + min(InkWalker.greetings, 1 + Int(greeting * Double(InkWalker.greetings)))
            : (way > 0 && way < 1 ? 1 + Int(gone / 34) % InkWalker.steps : 0)
        // From the first picture on, because that one stands for the film wherever it is sent.
        let opening = 1 - EmakiMath.smoothstep(2.4, 3.2, time), closing = EmakiMath.smoothstep(seconds - 3, seconds - 2, time)
        return Moment(
            left: EmakiMath.clamp(x - wide / 2, 0, 1000 - wide), bottom: EmakiMath.clamp(up - tall * 0.4, 0, height - tall), width: wide, height: tall, x: x, up: up, figure: figure,
            isTurned: figure > 0 && figure <= InkWalker.steps && slope < 0, opening: opening, closing: closing,
            day: (moons.last { $0.foot <= up + 60 } ?? moons.first)?.day ?? 1)
    }

    /// What it sounds like in the app. The film that is shared has no sound, so that anybody can add their own.
    static func sound(on day: Double) -> InkSounds {
        switch day {
        case 60..<150: .birds
        case 150..<244: .stream
        case 244..<274: .crickets
        default: .forest
        }
    }

    /// Around the turn of the year there is light in the window of the house, where the years are.
    static func isSeason(_ date: Date, calendar: Calendar = .current) -> Bool {
        let day = calendar.dateComponents([.month, .day], from: date)
        return day.month == 12 && day.day ?? 0 >= 21 || day.month == 1 && day.day ?? 9 <= 6
    }
}
