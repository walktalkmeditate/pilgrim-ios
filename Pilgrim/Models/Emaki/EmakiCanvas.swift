import CoreGraphics
import Foundation

/// One sheet of paper: a float buffer that pigments multiply into, and an
/// alpha-only scratch sheet where Core Graphics draws shapes before they are
/// pressed onto the paper as ink.
final class EmakiCanvas {
    static let width = 1000
    static let height = 1500
    static let w = 1000.0
    static let h = 1500.0

    struct Box {
        var x0, y0, x1, y1: Double
        static let page = Box(x0: 0, y0: 0, x1: EmakiCanvas.w, y1: EmakiCanvas.h)
    }

    let pixels: UnsafeMutablePointer<Float>
    /// What mist and water lift toward. Night scenes change it part way.
    var paper: EmakiPigment
    var damp = 1.0
    /// Where this sheet begins in a longer painting. What crosses the edge between two sheets then has the same noise on both.
    var top = 0.0
    /// One sheet of a longer painting has no edges of its own to shade.
    var isWindow = false
    var owners = EmakiOwnerMap()
    /// Whose marks are being painted right now.
    var claimants: [EmakiOwner] = []
    let brush: CGContext
    private let mask: UnsafeMutablePointer<UInt8>
    private let noise = EmakiNoise.shared
    /// Some of the painting was skipped, so none of it may be shown.
    private(set) var isAbandoned = false

    init?(paper: EmakiPigment) {
        let count = Self.width * Self.height
        let mask = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        mask.initialize(repeating: 0, count: count)
        guard let brush = CGContext(
            data: mask, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else {
            mask.deallocate()
            return nil
        }
        // The reference counts y downward; Core Graphics counts it upward.
        brush.translateBy(x: 0, y: CGFloat(Self.height))
        brush.scaleBy(x: 1, y: -1)
        self.mask = mask
        self.brush = brush
        self.paper = paper
        pixels = .allocate(capacity: count * 3)
        for index in 0..<count {
            pixels[index * 3] = Float(paper.x)
            pixels[index * 3 + 1] = Float(paper.y)
            pixels[index * 3 + 2] = Float(paper.z)
        }
    }

    deinit {
        pixels.deallocate()
        mask.deallocate()
    }

    // MARK: - Single pixels

    @inline(__always)
    func ink(_ index: Int, _ density: Double, _ pigment: EmakiPigment) {
        let k = index * 3
        pixels[k] = Float(Double(pixels[k]) * exp(-density * pigment.x))
        pixels[k + 1] = Float(Double(pixels[k + 1]) * exp(-density * pigment.y))
        pixels[k + 2] = Float(Double(pixels[k + 2]) * exp(-density * pigment.z))
    }

    @inline(__always)
    func lift(_ index: Int, _ amount: Double, _ color: EmakiPigment) {
        let k = index * 3
        pixels[k] += Float((color.x - Double(pixels[k])) * amount)
        pixels[k + 1] += Float((color.y - Double(pixels[k + 1])) * amount)
        pixels[k + 2] += Float((color.z - Double(pixels[k + 2])) * amount)
    }

    /// Runs `row` for every y in the range, several rows at once. A row may
    /// touch only its own pixels and must not draw from an EmakiRandom.
    func rows(_ range: Range<Int>, _ row: (Int) -> Void) {
        guard !range.isEmpty, !isAbandoned else { return }
        guard EmakiWork.isWanted() else {
            isAbandoned = true
            return
        }
        let bands = min(12, range.count)
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            let from = range.lowerBound + range.count * band / bands
            let to = range.lowerBound + range.count * (band + 1) / bands
            for y in from..<to { row(y) }
        }
    }

    // MARK: - Scratch sheet

    /// Reads the scratch sheet inside `box`, hands each touched pixel to
    /// `apply`, then wipes the scratch sheet clean.
    private func consume(_ box: Box, _ apply: (_ index: Int, _ x: Int, _ y: Int, _ alpha: Double) -> Void) {
        let x0 = max(0, Int(box.x0)), y0 = max(0, Int(box.y0))
        let x1 = min(Self.width, Int(box.x1)), y1 = min(Self.height, Int(box.y1))
        guard x1 > x0, y1 > y0 else { return }
        brush.flush()
        let mask = self.mask
        rows(y0..<y1) { y in
            for x in x0..<x1 {
                let value = mask[y * Self.width + x]
                if value != 0 { apply(y * Self.width + x, x, y, Double(value) / 255) }
            }
        }
        claim(box) { x, y in
            stride(from: y, to: y + Self.ownerCell, by: 3).contains { row in
                stride(from: x, to: x + Self.ownerCell, by: 3).contains { mask[row * Self.width + $0] > 60 }
            }
        }
        mask.update(repeating: 0, count: Self.width * Self.height)
    }

    /// Which pixels of a patch the scratch sheet covers, row by row. Wipes the scratch sheet clean.
    func readScratch(_ columns: Range<Int>, _ rows: Range<Int>) -> [Bool] {
        brush.flush()
        var covered: [Bool] = []
        covered.reserveCapacity(rows.count * columns.count)
        for row in rows {
            for column in columns { covered.append(mask[row * Self.width + column] > 127) }
        }
        mask.update(repeating: 0, count: Self.width * Self.height)
        return covered
    }

    /// Stamps the scratch sheet as pigment. `grain` is how much the paper breaks it up.
    func press(_ pigment: EmakiPigment, _ strength: Double, _ box: Box = .page, grain: Double = 0.5) {
        let noise = self.noise, top = self.top
        consume(box) { index, x, y, alpha in
            let speckle = 1 - grain + 2 * grain * noise(Double(x) * 0.4, (Double(y) + top) * 0.4)
            self.ink(index, alpha * strength * speckle, pigment)
        }
    }

    /// Lifts the paper toward a color wherever the scratch sheet was drawn on.
    func wipe(_ color: EmakiPigment, _ amount: Double, _ box: Box = .page) {
        consume(box) { index, _, _, alpha in self.lift(index, alpha * amount, color) }
    }

    /// Like `press`, with the ink pooling, so a flat silhouette reads as one loaded brush.
    func pool(_ pigment: EmakiPigment, _ strength: Double, _ box: Box) {
        // One sheet of a longer painting may show only the lower half of a shape, which pools as the whole does.
        let x0 = Double(max(0, Int(box.x0))), y0 = isWindow ? box.y0.rounded(.down) : Double(max(0, Int(box.y0)))
        let scale = 110 / (box.y1 - box.y0), noise = self.noise, top = self.top
        consume(box) { index, x, y, alpha in
            let lx = Double(x) - x0, ly = Double(y) - y0
            let pooled = 0.55 + 0.95 * noise.fractal(lx * 0.07 * scale * 1.4 + 3, ly * 0.10 * scale * 1.4, 3)
            let speckle = 0.86 + 0.28 * noise(Double(x) * 0.4, (Double(y) + top) * 0.4)
            self.ink(index, alpha * strength * pooled * speckle, pigment)
        }
    }

    // MARK: - Finished picture

    func image() -> CGImage? {
        let bytesPerRow = Self.width * 4
        var bytes = [UInt8](repeating: 255, count: bytesPerRow * Self.height)
        let paperGrain = EmakiPaper.shared.grain, pixels = self.pixels, isWindow = self.isWindow
        // Every other sheet has its paper upside down, so the grain runs on across the edge.
        let isTurned = isWindow && !Int((top / Self.h).rounded()).isMultiple(of: 2)
        bytes.withUnsafeMutableBufferPointer { out in
            let base = out.baseAddress!
            rows(0..<Self.height) { y in
                for x in 0..<Self.width {
                    let index = y * Self.width + x
                    let dx = (Double(x) - Self.w / 2) / Self.w, dy = (Double(y) - Self.h / 2) / Self.h
                    let vignette = isWindow ? 1 : 1 - 0.055 * pow((dx * dx + dy * dy).squareRoot() * 1.45, 3)
                    for channel in 0..<3 {
                        let value = Double(pixels[index * 3 + channel])
                        let lit = value * vignette + Double(paperGrain[isTurned ? (Self.height - 1 - y) * Self.width + x : index]) * (0.45 + 0.75 * value)
                        base[index * 4 + channel] = UInt8((255 * EmakiMath.clamp(lit)).rounded(.toNearestOrEven))
                    }
                }
            }
        }
        guard !isAbandoned, let provider = CGDataProvider(data: Data(bytes) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: Self.width, height: Self.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

/// The sheet's own tooth and fibers, the same under every painting.
struct EmakiPaper {
    static let shared = EmakiPaper()
    let grain: UnsafeMutablePointer<Float>

    private init() {
        let width = EmakiCanvas.width, height = EmakiCanvas.height, noise = EmakiNoise.shared
        let grain = UnsafeMutablePointer<Float>.allocate(capacity: width * height)
        for row in 0..<height {
            for column in 0..<width {
                let x = Double(column), y = Double(row)
                let tooth = (noise(x * 0.9, y * 0.9) - 0.5) * 0.03
                let cloud = (noise.fractal(x * 0.012, y * 0.012, 3) - 0.5) * 0.05
                let laid = (noise(x * 0.02, y * 0.55) - 0.5) * 0.014
                grain[row * width + column] = Float(tooth + cloud + laid)
            }
        }
        let r = EmakiRandom(99)
        for _ in 0..<520 {
            var x = r() * EmakiCanvas.w, y = r() * EmakiCanvas.h, angle = r() * 6.28
            let sign: Double = r() < 0.5 ? -1 : 1
            let shade = sign * (0.012 + r() * 0.022), length = 20 + r() * 90
            var step = 0.0
            while step < length {
                angle += (r() - 0.5) * 0.16
                x += cos(angle)
                y += sin(angle)
                if x > 0, x < EmakiCanvas.w, y > 0, y < EmakiCanvas.h {
                    let index = Int(y) * width + Int(x)
                    grain[index] = Float(Double(grain[index]) + shade)
                }
                step += 1
            }
        }
        self.grain = grain
    }
}
