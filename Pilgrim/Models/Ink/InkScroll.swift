import Foundation

/// Turns the numbers of a walk into the scroll. The same walk makes the same one, on both phones.
struct InkScroll: Sendable {
    struct Numbers: Sendable {
        var meters: Double
        var isMeditating = false, isSpeaking = false
        var seek: SeekGlanceState?
        var honor: HonorGlanceState?
        /// How high the sun stands.
        var sun: Double
    }

    private static let most = 12, apart = 45
    private let unit: Double
    private let order: [InkTile.Kind], meets: Int, guest: InkTile.Visitor
    private var tile = InkTile()
    /// Which kilometer or mile the scene is, and where the walk had come when it was last told.
    private var stretch = 0, before = 0.0
    private var next = 0, scenes = 0
    private var hasMet = false
    /// How far the walk had come when they arrived, or when the last clearing was found.
    private var arrived: Double?

    init(seed: Int, isImperial: Bool) {
        unit = isImperial ? 1609.344 : 1000
        let r = EmakiRandom(seed)
        func pick(_ count: Int) -> Int { Int(r() * Double(count)) }
        var kinds: [InkTile.Kind] = [.tree, .water, .pines, .lantern], order: [InkTile.Kind] = []
        while !kinds.isEmpty { order.append(kinds.remove(at: pick(kinds.count))) }
        self.order = order
        meets = 1 + pick(2)
        guest = [.hare, .fox, .deer][pick(3)]
    }

    mutating func next(_ numbers: Numbers) -> InkTile {
        let hasMoved = numbers.meters - before >= 1
        before = numbers.meters
        tile.count += 1
        if let light = InkHomeLight.closest(to: numbers.sun) { tile.light = light }
        if !stays(numbers) { roll(to: wanted(numbers), numbers.meters) }
        if numbers.isMeditating, tile.kind != .water { roll(to: .water, numbers.meters) }
        let place = numbers.isMeditating ? min(860, max(280, place(numbers))) : place(numbers)
        // Buckets of distance go up and down, and nobody walks backward for that.
        if numbers.honor?.isOnWay ?? true || tile.kind != .gate { tile.x = max(tile.x, place) }
        tile.mist = tile.kind == .clearing ? mist(numbers.seek) : 0
        tile.figure = numbers.isMeditating ? .sitting : hasMoved && numbers.honor?.isOnWay ?? true ? .walking : .standing
        if numbers.isSpeaking, tile.lights.count < Self.most, tile.x - (tile.lights.last ?? -Self.apart) >= Self.apart { tile.lights.append(tile.x) }
        return tile
    }

    /// The walk is over. They are at the house, and take off their hat.
    mutating func home() -> InkTile {
        if tile.kind != .home {
            tile.turn += 1
            tile.isBack = true
        }
        tile.count += 1
        (tile.kind, tile.x, tile.figure, tile.lights, tile.visitor, tile.mist) = (.home, 345, .greeting, [], nil, 0)
        return tile
    }

    // MARK: - From scene to scene

    /// The gate and the clearing are where they are, however many kilometers end on the way there.
    private mutating func stays(_ numbers: Numbers) -> Bool {
        switch tile.kind {
        case .gate:
            if numbers.honor?.isArrived ?? false, arrived == nil { arrived = numbers.meters }
            if let arrived { return numbers.meters < arrived + unit }
            return Double(numbers.honor?.distanceRemainingBucketMeters ?? .max) < unit + 300
        case .clearing:
            if numbers.seek?.isComplete ?? false {
                arrived = arrived ?? numbers.meters
                return numbers.meters < (arrived ?? 0) + unit
            }
            return Double(numbers.seek?.distanceBucketMeters ?? .max) < 1000
        default:
            return special(numbers) == nil && Int(numbers.meters / unit) == stretch
        }
    }

    private func special(_ numbers: Numbers) -> InkTile.Kind? {
        if let honor = numbers.honor, !honor.isArrived, Double(honor.distanceRemainingBucketMeters) < unit { return .gate }
        if let seek = numbers.seek, !seek.isComplete, seek.distanceBucketMeters < 1000 { return .clearing }
        return nil
    }

    private mutating func wanted(_ numbers: Numbers) -> InkTile.Kind {
        if let special = special(numbers) { return special }
        if order[next % order.count] == tile.kind { next += 1 }
        defer { next += 1 }
        return order[next % order.count]
    }

    private mutating func roll(to kind: InkTile.Kind, _ meters: Double) {
        tile.turn += 1
        scenes += 1
        stretch = Int(meters / unit)
        arrived = nil
        (tile.kind, tile.x, tile.lights, tile.visitor) = (kind, 0, [], nil)
        guard !hasMet, scenes >= meets, order.contains(kind) else { return }
        hasMet = true
        // On a lake there is only one who can stand.
        tile.visitor = kind == .water ? .crane : guest
    }

    // MARK: - In the scene

    private func place(_ numbers: Numbers) -> Int {
        let part = (numbers.meters / unit).truncatingRemainder(dividingBy: 1)
        switch tile.kind {
        case .home: return Int(290 + 600 * part)
        case .gate:
            if let arrived { return InkTile.gate + Int(130 * min(1, (numbers.meters - arrived) / unit)) }
            return Int(110 + 650 * (1 - min(1, Double(numbers.honor?.distanceRemainingBucketMeters ?? 0) / unit)))
        case .clearing: return Int(110 + 490 * (1 - min(1, Double(numbers.seek?.distanceBucketMeters ?? 0) / 1000)))
        default: return Int(110 + 780 * part)
        }
    }

    private func mist(_ seek: SeekGlanceState?) -> Double {
        guard let seek, !seek.isComplete else { return 0 }
        return min(1, Double(seek.distanceBucketMeters) / 900)
    }
}
