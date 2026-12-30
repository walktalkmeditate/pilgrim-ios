import Foundation

/// What the land sounds like, by where somebody is on it. The names are those of the soundscapes the app has already.
enum InkSounds: String, CaseIterable {
    case stream = "gentle-stream", birds = "morning-birds", crickets = "evening-crickets", rain = "rain-forest", forest = "deep-forest", fire = "crackling-fire"

    /// An eighth of what the walker has set for a soundscape. It should hardly be noticed.
    static let loudness = 0.13

    /// The one that is nearest at `up`. Between places it is the forest.
    static func at(_ up: Double, on land: InkLand, calendar: Calendar = .current) -> InkSounds {
        var amounts: [InkSounds: Double] = [.forest: 0.12]
        func add(_ sound: InkSounds, _ amount: Double) { amounts[sound] = max(amounts[sound] ?? 0, amount) }
        let near = land.places.filter { abs($0.up - up) < 460 }
        for place in near {
            let far = abs(place.up - up)
            if place.hasWater { add(.stream, 1 - far / 270) }
            if place.trace?.kind == .teahouse { add(.fire, 1.3 - far / 320) }
        }
        if let place = near.min(by: { abs($0.up - up) < abs($1.up - up) }), !place.walk.isReleased {
            let close = 1.15 - abs(place.up - up) / 460, hour = calendar.component(.hour, from: place.walk.start), day = land.day(at: place.up) ?? 0
            if [.lightRain, .heavyRain, .thunderstorm].contains(place.walk.condition) {
                add(.rain, close * 1.3)
            } else if (4..<10).contains(hour), (60..<244).contains(day) {
                add(.birds, close)
            } else if hour >= 19, (121..<274).contains(day) {
                add(.crickets, close)
            }
        }
        for moon in land.moons where moon.hasSky { add(.forest, 0.95 - abs(moon.top - 330 - up) / 440) }
        if let door = land.door { add(.fire, 1.3 - abs(door.up - up) / 380) }
        // In a fixed order, or two that are as near would take turns.
        return allCases.max { amounts[$0] ?? 0 < amounts[$1] ?? 0 } ?? .forest
    }
}

/// One sound at a time: it comes with the movement of the land and goes with it, and one is gone before the next begins.
struct InkMixer: Equatable {
    private(set) var current: InkSounds?
    private(set) var moving = 0.0, gain = 0.0
    private var waited = 0.0

    var loudness: Double { moving * gain }
    /// Nothing can be heard any more, and nothing needs to go on.
    var isOver: Bool { current == nil }

    mutating func pass(_ seconds: Double, isMoving: Bool, wanted: InkSounds) {
        moving += ((isMoving ? 1 : 0) - moving) * min(1, seconds * (isMoving ? 1.6 : 2))
        if !isMoving, moving < 0.02 {
            self = InkMixer()
            return
        }
        guard let current else {
            (self.current, gain, waited) = (wanted, 0, 0)
            return
        }
        // Whoever goes by quickly does not hear every pond.
        waited = wanted == current ? 0 : waited + seconds
        gain = EmakiMath.clamp(gain + seconds / 0.8 * (waited > 0.6 ? -1 : 1))
        if gain == 0, waited > 0.6 { (self.current, waited) = (wanted, 0) }
    }
}

/// A drop that falls into water, each a little higher than the one before.
enum InkDrop {
    static let rate = 22_050
    private static let steps = [0.0, 2, 4, 7, 9, 12, 14, 16, 19, 21]

    static func samples(_ number: Int) -> [Int16] {
        let pitch = 523 * pow(2, steps[number % steps.count] / 12)
        var turn = 0.0
        return (0..<Int(Double(rate) * 0.9)).map { index in
            let time = Double(index) / Double(rate), rise = min(1, time / 0.05)
            turn += 2 * .pi * pitch * (0.92 + 0.08 * rise) / Double(rate)
            let loud = min(1, time / 0.01) * exp(-time * 6.6) * min(1, (0.9 - time) / 0.05)
            return Int16(sin(turn) * loud * 30_000)
        }
    }

    /// As a file that never touches the disk.
    static func file(_ number: Int) -> Data {
        let samples = samples(number)
        var data = Data()
        func add<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8)
        add(UInt32(36 + samples.count * 2).littleEndian)
        data.append(contentsOf: "WAVEfmt ".utf8)
        add(UInt32(16).littleEndian)
        add(UInt16(1).littleEndian)
        add(UInt16(1).littleEndian)
        add(UInt32(rate).littleEndian)
        add(UInt32(rate * 2).littleEndian)
        add(UInt16(2).littleEndian)
        add(UInt16(16).littleEndian)
        data.append(contentsOf: "data".utf8)
        add(UInt32(samples.count * 2).littleEndian)
        samples.forEach { add($0.littleEndian) }
        return data
    }
}
