import Foundation

enum EmakiOwner: Equatable {
    /// `EmakiMonth.Walk.index`, and the position in `EmakiMonth.released`.
    case walk(Int), released(Int)
}

/// Who painted each tenth of the page. Small, because a fingertip is large.
struct EmakiOwnerMap {
    static let columns = 100
    static let rows = 150
    /// 0 is nobody, positive a walk, negative a released walk; both count from one.
    private var cells = [Int16](repeating: 0, count: columns * rows)

    static let byteCount = columns * rows * MemoryLayout<Int16>.size

    init() {}

    init?(_ data: Data) {
        guard data.count == Self.byteCount else { return nil }
        _ = cells.withUnsafeMutableBytes { data.copyBytes(to: $0) }
    }

    var data: Data { cells.withUnsafeBytes { Data($0) } }

    mutating func claim(column: Int, row: Int, for owner: EmakiOwner) {
        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return }
        cells[row * Self.columns + column] = switch owner {
        case .walk(let index): Int16(index + 1)
        case .released(let index): -Int16(index + 1)
        }
    }

    func owner(x: Double, y: Double) -> EmakiOwner? {
        guard x >= 0, x < 1, y >= 0, y < 1 else { return nil }
        return owner(column: Int(x * Double(Self.columns)), row: Int(y * Double(Self.rows)))
    }

    func owner(column: Int, row: Int) -> EmakiOwner? {
        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return nil }
        let value = Int(cells[row * Self.columns + column])
        if value == 0 { return nil }
        return value > 0 ? .walk(value - 1) : .released(-value - 1)
    }

    /// The nearest owner a fingertip there would cover.
    func owner(near x: Double, _ y: Double) -> EmakiOwner? {
        let column = Int((x * Double(Self.columns)).rounded(.down)), row = Int((y * Double(Self.rows)).rounded(.down)), reach = 4
        let around = (-reach...reach).flatMap { down in (-reach...reach).map { (across: $0, down: down) } }
        return around.filter { $0.across * $0.across + $0.down * $0.down <= reach * reach }
            .sorted { $0.across * $0.across + $0.down * $0.down < $1.across * $1.across + $1.down * $1.down }
            .lazy.compactMap { owner(column: column + $0.across, row: row + $0.down) }.first
    }
}

extension EmakiCanvas {
    /// How many pixels one cell of the owner map is wide and tall.
    static let ownerCell = width / EmakiOwnerMap.columns

    /// Gives the claimants every cell in `box` that `isPainted` accepts. Several claimants share the
    /// mark side by side. Call it after `rows`, never inside, because rows run at the same time.
    func claim(_ box: Box, where isPainted: (_ x: Int, _ y: Int) -> Bool) {
        guard !claimants.isEmpty else { return }
        let cell = Self.ownerCell, size = Double(cell)
        var painted: [(column: Int, row: Int)] = []
        for row in EmakiMath.span(box.y0 / size, box.y1 / size, limit: EmakiOwnerMap.rows) {
            for column in EmakiMath.span(box.x0 / size, box.x1 / size, limit: EmakiOwnerMap.columns)
            where isPainted(column * cell, row * cell) {
                painted.append((column, row))
            }
        }
        guard let left = painted.map(\.column).min(), let right = painted.map(\.column).max() else { return }
        for place in painted {
            let share = (place.column - left) * claimants.count / (right - left + 1)
            owners.claim(column: place.column, row: place.row, for: claimants[share])
        }
    }

    /// Like `claim`, asking only about the middle of each cell.
    func claimMiddles(_ box: Box, where isInside: (_ x: Double, _ y: Double) -> Bool) {
        let half = Self.ownerCell / 2
        claim(box) { isInside(Double($0 + half), Double($1 + half)) }
    }
}

extension EmakiStage {
    /// Whatever is painted here is this walk's.
    func owned<Result>(by walk: EmakiMonth.Walk?, _ paint: () -> Result) -> Result {
        owned(by: walk.map { [.walk($0.index)] } ?? [], paint)
    }

    /// Whatever is painted here belongs to these walks together, each to a stretch of it.
    func shared<Result>(by walks: [EmakiMonth.Walk], _ paint: () -> Result) -> Result {
        owned(by: walks.map { .walk($0.index) }, paint)
    }

    /// Whose turn it is for one mark of several: every walk gets a mark, or shares one when there are not enough.
    func walks(at mark: Int, of marks: Int) -> [EmakiMonth.Walk] { Self.turn(mark, of: marks, among: month.walks) }

    static func turn(_ mark: Int, of marks: Int, among walks: [EmakiMonth.Walk]) -> [EmakiMonth.Walk] {
        guard walks.count > marks else { return walks.isEmpty ? [] : [walks[mark % walks.count]] }
        return stride(from: mark, to: walks.count, by: marks).map { walks[$0] }
    }

    func owned<Result>(by claimants: [EmakiOwner], _ paint: () -> Result) -> Result {
        let before = canvas.claimants
        canvas.claimants = claimants
        defer { canvas.claimants = before }
        return paint()
    }
}
