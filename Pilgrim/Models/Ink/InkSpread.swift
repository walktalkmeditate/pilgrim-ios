import Foundation

/// Ink that runs out through wet paper. For each spot of a small picture of the page it knows when the ink arrives, from 0 to 1,
/// so that a frame only has to look at the clock.
struct InkSpread: Sendable {
    /// Wide enough for an edge that looks brushed once it is enlarged, and small enough to work through in every frame.
    static let width = 200

    let width, height: Int
    private(set) var arrivals: [Float]

    /// How long a spot takes from the first wetness until it is covered.
    private static let soaking: Float = 0.07

    /// From where a finger touched the page, in the measures of this picture.
    init(from x: Double, _ y: Double, width: Int = Self.width, height: Int, seed: Int = 0) {
        let across = max(x, Double(width) - x), down = max(y, Double(height) - y)
        let far = max(1, (across * across + down * down).squareRoot())
        self.init(width: width, height: height, seed: seed) { column, row in
            ((column - x) * (column - x) + (row - y) * (row - y)).squareRoot() / far
        }
    }

    /// Along the way somebody walked, and from there into the paper.
    init(along route: [(x: Double, y: Double)], width: Int = Self.width, height: Int, seed: Int = 0) {
        let step = max(1, route.count / 90), way = stride(from: 0, to: route.count, by: step).map { route[$0] }
        // A lake is walked once around, and only then the ink runs on over the rest of the page.
        let last = Double(max(1, way.count - 1)), page = Double(width)
        self.init(width: width, height: height, seed: seed) { column, row in
            var first = Double.infinity
            for (index, place) in way.enumerated() {
                let away = ((column - place.x) * (column - place.x) + (row - place.y) * (row - place.y)).squareRoot()
                first = min(first, 0.6 * Double(index) / last + 0.62 * (max(0, away - 0.8) / page).squareRoot())
            }
            return first
        }
    }

    private init(width: Int, height: Int, seed: Int, _ arrival: (_ column: Double, _ row: Double) -> Double) {
        (self.width, self.height) = (width, height)
        let noise = EmakiNoise.shared, turn = Double(seed % 251), scale = 200 / Double(width)
        var times = [Float](repeating: 0, count: width * height)
        for row in 0..<height {
            for column in 0..<width {
                let x = Double(column) * scale, y = Double(row) * scale, time = arrival(Double(column), Double(row))
                // Paper drinks unevenly, and more so the farther the ink has come.
                let uneven = (noise.fractal(x * 0.022 + turn, y * 0.022 + turn, 2) - 0.5) * 0.3 + (noise.fractal(x * 0.11, y * 0.11 + turn, 2) - 0.5) * 0.05
                times[row * width + column] = Float(max(0, time + uneven * EmakiMath.smoothstep(0, 0.35, time)))
            }
        }
        let last = max(0.0001, times.max() ?? 1)
        // A hair less, or rounding would leave the last spot not quite covered.
        arrivals = times.map { $0 / last * (0.999 - Self.soaking) }
    }

    /// How far each spot is covered at `time`, from 0 to 255.
    func covered(at time: Double) -> [UInt8] {
        let now = Float(time)
        return arrivals.map { UInt8(255 * min(1, max(0, (now - $0) / Self.soaking))) }
    }

    /// The wet rim that runs ahead of it, where the pigment gathers.
    func rim(at time: Double) -> [UInt8] {
        let now = Float(time)
        return arrivals.map { arrival in
            let since = (now - arrival) / Self.soaking
            guard since > 0, since < 2.4 else { return 0 }
            return UInt8(255 * (since < 1 ? since : (2.4 - since) / 1.4) * 0.6)
        }
    }

    /// Quick out of the brush, and slower the farther it has to go.
    static func eased(_ time: Double) -> Double {
        let left = 1 - EmakiMath.clamp(time)
        return 1 - left * left
    }
}
