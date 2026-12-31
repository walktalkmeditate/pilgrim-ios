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
    /// The next one in the order, and how many scenes there were.
    private var next = 0, scenes = 0
    private var hasMet = false
    /// How far the walk had come when they arrived, or when the last clearing was found.
    private var arrived: Double?
    /// Another scene than the one that lies ready was needed. It is laid out with this update, and the next one, which should not be long
    /// in coming, rolls to it.
    private(set) var isWaiting = false

    init(seed: Int, isImperial: Bool) {
        unit = isImperial ? 1609.344 : 1000
        let r = EmakiRandom(seed)
        func pick(_ count: Int) -> Int { Int(r() * Double(count)) }
        var kinds: [InkTile.Kind] = [.tree, .water, .pines, .lantern], order: [InkTile.Kind] = []
        while !kinds.isEmpty { order.append(kinds.remove(at: pick(kinds.count))) }
        self.order = order
        meets = 1 + pick(2)
        guest = [.hare, .fox, .deer][pick(3)]
        tile.coming = ready(usual(after: .home).kind)
    }

    mutating func next(_ numbers: Numbers) -> InkTile {
        let hasMoved = numbers.meters - before >= 1
        before = numbers.meters
        tile.count += 1
        (tile.from, tile.left) = (tile.x, nil)
        if let light = InkHomeLight.closest(to: numbers.sun) { tile.light = light }
        go(numbers)
        let place = numbers.isMeditating && tile.scene.kind == .water ? min(860, max(280, place(numbers))) : place(numbers)
        // Off the way they stand still, wherever they are. Buckets of distance go up and down, and nobody walks backward for that.
        if numbers.honor?.isOnWay ?? true || tile.isRolling { tile.x = max(tile.x, place) }
        tile.scene.mist = tile.scene.kind == .clearing ? mist(numbers.seek) : 0
        tile.figure = numbers.isMeditating && tile.scene.kind == .water ? .sitting : hasMoved && numbers.honor?.isOnWay ?? true ? .walking : .standing
        if numbers.isSpeaking, tile.scene.lights.count < Self.most, tile.x - (tile.scene.lights.last ?? -Self.apart) >= Self.apart { tile.scene.lights.append(tile.x) }
        return tile
    }

    /// The walk is over. They are at the house, and take off their hat.
    mutating func home() -> InkTile {
        (tile.from, tile.left) = (tile.x, nil)
        if tile.scene.kind != .home {
            (tile.left, tile.isBack) = (tile.scene, true)
            tile.turn += 1
        }
        tile.count += 1
        tile.coming = tile.scene.kind == .home ? tile.coming : tile.scene
        (tile.scene, tile.x, tile.figure) = (.init(), 345, .greeting)
        return tile
    }

    // MARK: - From scene to scene

    /// The gate and the clearing are where they are, however many kilometers end on the way there.
    private mutating func stays(_ numbers: Numbers) -> Bool {
        switch tile.scene.kind {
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
        case .water where numbers.isMeditating: return true
        default:
            return special(numbers) == nil && Int(numbers.meters / unit) == stretch
        }
    }

    private func special(_ numbers: Numbers) -> InkTile.Kind? {
        if let honor = numbers.honor, !honor.isArrived, Double(honor.distanceRemainingBucketMeters) < unit { return .gate }
        if let seek = numbers.seek, !seek.isComplete, seek.distanceBucketMeters < 1000 { return .clearing }
        return nil
    }

    /// Rolls on if it is time, and if what is wanted lies ready.
    private mutating func go(_ numbers: Numbers) {
        isWaiting = false
        let usual = usual(after: tile.scene.kind)
        let wanted: InkTile.Kind? = numbers.isMeditating && tile.scene.kind != .water ? .water : stays(numbers) ? nil : special(numbers) ?? usual.kind
        guard let wanted else { return }
        guard tile.coming.kind == wanted else {
            tile.coming = ready(wanted)
            isWaiting = true
            return
        }
        if wanted == usual.kind { next = usual.place + 1 }
        (tile.left, tile.scene, tile.x) = (tile.scene, tile.coming, 0)
        tile.turn += 1
        scenes += 1
        stretch = Int(numbers.meters / unit)
        arrived = nil
        hasMet = hasMet || tile.scene.visitor != nil
        tile.coming = ready(self.usual(after: wanted).kind)
    }

    private func usual(after kind: InkTile.Kind) -> (kind: InkTile.Kind, place: Int) {
        let place = order[next % order.count] == kind ? next + 1 : next
        return (order[place % order.count], place)
    }

    /// A scene as it is before anybody has been in it.
    private func ready(_ kind: InkTile.Kind) -> InkTile.Scene {
        var scene = InkTile.Scene(kind: kind, mist: kind == .clearing ? 1 : 0)
        // On a lake there is only one who can stand.
        if !hasMet, scenes + 1 >= meets, order.contains(kind) { scene.visitor = kind == .water ? .crane : guest }
        return scene
    }

    // MARK: - In the scene

    private func place(_ numbers: Numbers) -> Int {
        let part = (numbers.meters / unit).truncatingRemainder(dividingBy: 1)
        switch tile.scene.kind {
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
