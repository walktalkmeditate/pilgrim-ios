import Foundation

/// Paper = 1. A pigment says how strongly each channel is absorbed, so
/// washes darken one another the way ink does: paper * exp(-density * pigment).
typealias EmakiPigment = SIMD3<Double>

enum EmakiMath {
    @inline(__always)
    static func clamp(_ x: Double, _ low: Double = 0, _ high: Double = 1) -> Double {
        x < low ? low : (x > high ? high : x)
    }

    @inline(__always)
    static func smoothstep(_ from: Double, _ to: Double, _ x: Double) -> Double {
        let t = clamp((x - from) / (to - from))
        return t * t * (3 - 2 * t)
    }

    @inline(__always)
    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    @inline(__always)
    static func mix(_ a: EmakiPigment, _ b: EmakiPigment, _ t: Double) -> EmakiPigment { a + (b - a) * t }

    /// The seed is truncated toward zero to 32 bits, as the reference does.
    static func seed(_ x: Double) -> Int { Int(x.truncatingRemainder(dividingBy: 4_294_967_296)) }
}

/// Mulberry32. A class, because a scene hands one stream of chance to many
/// helpers and each must continue where the last one stopped.
final class EmakiRandom {
    private var state: UInt32

    init(_ seed: Int) { state = UInt32(truncatingIfNeeded: seed) }

    func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    func callAsFunction() -> Double { next() }
}

/// Value noise on a fixed 256 x 256 lattice. Immutable once built, so bands
/// of one painting can read it from several threads.
struct EmakiNoise {
    static let shared = EmakiNoise()
    private let lattice: UnsafeMutablePointer<Float>

    private init() {
        lattice = .allocate(capacity: 65_536)
        let random = EmakiRandom(7)
        for index in 0..<65_536 { lattice[index] = Float(random.next()) }
    }

    @inline(__always)
    func cell(_ index: Int) -> Double { Double(lattice[index & 65_535]) }

    @inline(__always)
    func callAsFunction(_ x: Double, _ y: Double) -> Double {
        let left = x.rounded(.down), top = y.rounded(.down)
        let column = Int(left), row = Int(top)
        var fx = x - left, fy = y - top
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        let a = column & 255, b = (column + 1) & 255
        let c = (row & 255) << 8, d = ((row + 1) & 255) << 8
        let upper = Double(lattice[a + c]) * (1 - fx) + Double(lattice[b + c]) * fx
        let lower = Double(lattice[a + d]) * (1 - fx) + Double(lattice[b + d]) * fx
        return upper * (1 - fy) + lower * fy
    }

    @inline(__always)
    func fractal(_ startX: Double, _ startY: Double, _ octaves: Int = 4) -> Double {
        var x = startX, y = startY, sum = 0.0, amplitude = 0.5, total = 0.0, octave = 0
        while octave < octaves {
            sum += amplitude * self(x, y)
            total += amplitude
            amplitude *= 0.5
            x = x * 2.03 + 17.1
            y = y * 2.01 + 5.3
            octave += 1
        }
        return sum / total
    }
}
