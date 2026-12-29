import Foundation

/// Everything the Emaki says, on screen and aloud.
enum EmakiWords {
    static func name(of moon: Int) -> String { LunationCalendar.moonName(for: LunationCalendar.lunation(at: moon)) }

    /// The month of its full moon, because the same names come back every year.
    static func month(of moon: Int) -> String {
        LunationCalendar.lunation(at: moon).fullMoon.formatted(.dateTime.month(.wide).year())
    }

    static func count(_ walks: Int) -> String {
        switch walks {
        case 0: "no walks"
        case 1: "one walk"
        default: "\(walks) walks"
        }
    }

    static func day(_ date: Date) -> String { date.formatted(.dateTime.weekday(.wide).month(.wide).day()) }

    static func distance(_ km: Double, in unit: UnitLength) -> String {
        let isMiles = unit == .miles, length = isMiles ? km / 1.609344 : km
        // "0.0" would say that nobody walked.
        if length < 0.1 { return String(format: isMiles ? "%.0f ft" : "%.0f m", isMiles ? length * 5280 : length * 1000) }
        return String(format: isMiles ? "%.1f mi" : "%.1f km", length)
    }

    // MARK: - Aloud

    /// Such as "Beaver Moon. A night of lanterns. Twenty-one walks. A lake you keep returning to. An owl has come."
    static func description(of composition: EmakiComposition) -> String {
        let month = composition.month, walks = month.walks.count + month.released.count
        var parts = [name(of: month.id)]
        parts.append(month.rule == .noWalks ? "Bare paper and a moon" : scene(composition.scene))
        switch month.rule {
        case .eclipse: parts.append("Gold on black, for the eclipse")
        case .blueMoon: parts.append("Painted all in blue, for the blue moon")
        case .noWalks, nil: break
        }
        parts.append(walks > 1 ? "\(spelled(walks)) walks" : count(walks).capitalizedFirst)
        if month.hasReturningLake, [.lakes, .tree, .range, .flock].contains(composition.scene) { parts.append("A lake you keep returning to") }
        if let visitor = month.visitor { parts.append("\(self.visitor(visitor)) has come") }
        return parts.joined(separator: ". ") + "."
    }

    private static func spelled(_ number: Int) -> String {
        NumberFormatter.localizedString(from: number as NSNumber, number: .spellOut).capitalizedFirst
    }

    static func scene(_ scene: EmakiSceneKind) -> String {
        switch scene {
        case .range: "A high range"
        case .lakes: "Lake country"
        case .river: "A river valley"
        case .lanterns: "A night of lanterns"
        case .tree: "One great tree"
        case .still: "Still water"
        case .reeds: "Reeds in wind"
        case .rain: "A bridge in rain"
        case .snow: "A snowfield"
        case .meadow: "A flower meadow"
        case .gates: "An avenue of gates"
        case .flock: "A great flock"
        }
    }

    static func visitor(_ visitor: EmakiVisitor) -> String {
        switch visitor {
        case .owl: "An owl"
        case .hare: "A hare"
        case .crane: "A crane"
        case .goose: "A wild goose"
        case .goat: "A mountain goat"
        case .crow: "A crow"
        case .frog: "A frog"
        case .fox: "A fox"
        case .kite: "A kite"
        case .dragonfly: "A dragonfly"
        case .deer: "A deer"
        case .turtle: "A turtle"
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
