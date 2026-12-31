import Foundation

/// How the walker notices that somebody holds them: the staff is set down and the hat comes off.
struct InkGreeting: Equatable {
    /// So long that a finger resting on the land for a moment means nothing.
    static let patience = 0.25
    /// From here on the walker has understood, and letting go sends them off.
    static let understood = 0.8

    private(set) var amount = 0.0
    var isUnderstood: Bool { amount >= Self.understood }
    /// 0 while they stand as always.
    var picture: Int { amount == 0 ? 0 : min(InkWalker.greetings, 1 + Int(amount * Double(InkWalker.greetings))) }

    /// True in the moment they understand.
    mutating func pass(_ seconds: Double, isHeld: Bool) -> Bool {
        let before = isUnderstood
        amount = EmakiMath.clamp(amount + seconds * (isHeld ? 2.6 : -4))
        return isUnderstood && !before
    }
}

/// A walk into the past, on a page 1000 wide. Nobody needs to look after it: it ends by itself.
struct InkStroll: Equatable {
    static let pace = 78.0, listening = 16.0
    /// Somebody may have put the phone down with the walker still on their way.
    static let limit = 1800.0
    /// Where nothing may glide, the land goes from walk to walk, and stays this long at each.
    static let stay = 4.0

    private(set) var speed = 0.0, seconds = 0.0
    var isOver: Bool { seconds >= Self.limit }

    /// How far they get. They slow down where they once talked.
    mutating func step(_ seconds: Double, isListening: Bool) -> Double {
        self.seconds += seconds
        speed += ((isListening ? Self.listening : Self.pace) - speed) * min(1, seconds * 1.4)
        return speed * seconds
    }

    /// The walk the walker comes by at `up`, where something was said.
    static func said(at up: Double, on land: InkLand) -> InkLand.Place? {
        land.places.last { $0.up < up + 40 && $0.up > up - 90 && $0.walk.talkMinutes > 0 && !$0.walk.isReleased }
    }

    /// The next walk further down.
    static func older(than up: Double, on land: InkLand) -> InkLand.Place? { land.places.last { $0.up < up - 30 } }
}

/// What is heard, and read, of a walk that is passed. Nobody asked for just this one, so it is never long.
struct InkPassing: Equatable {
    static let longest = 20.0, fade = 1.4

    let path: String?
    let words: String?
    let seconds: Double

    /// The first recording that has something to give, nil when there is none.
    init?(_ recordings: [InkVoices.Recording], isHeard: Bool, hasSound: (String) -> Bool) {
        for recording in recordings {
            let text = recording.words?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let sound = isHeard && !recording.path.isEmpty && recording.seconds > 0.5 && hasSound(recording.path)
            guard sound || !text.isEmpty else { continue }
            path = sound ? recording.path : nil
            words = text.isEmpty ? nil : InkVoices.beginning(of: text)
            let reading = 1.4 + Double(words?.count ?? 0) * 0.062
            seconds = min(Self.longest, max(reading, sound ? recording.seconds + 0.6 : 0))
            return
        }
        return nil
    }
}
