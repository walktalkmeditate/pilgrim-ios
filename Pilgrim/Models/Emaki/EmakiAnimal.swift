import CoreGraphics
import Foundation

/// An animal as a few brush strokes, in a 100-unit box with its feet on 100, facing right.
struct EmakiAnimal {
    enum Stroke {
        /// A loaded silhouette: shape, pigment, strength.
        case fill(String, EmakiPigment, Double)
        /// A line: shape, width, pigment, strength.
        case stroke(String, Double, EmakiPigment, Double)
        /// Bare paper inside a shape, or along a line of some width.
        case lift(String, Double)
        case liftLine(String, Double, Double)
    }

    /// How far above its feet it is drawn, for one that brings its own perch.
    var rise = 0.0
    let strokes: [Stroke]
}

extension EmakiPigment {
    static let rustFur = rust.blended(.ochre, 0.45)
    static let fawn = rust.blended(.sumi, 0.35)
    static let hatRed = EmakiPigment(0.14, 1.3, 1.45)
    static let pondGreen = moss.blended(.sumi, 0.25)
}

extension EmakiAnimal {
    static let heron = EmakiAnimal(strokes: [
        .stroke("M48 62L46 82L47 100M55 62L58 82L56 100", 1.7, .sumi, 1.9),
        .fill("M8 66C26 40 50 36 66 44C70 56 54 66 36 64C26 63 16 66 8 66Z", .slate.blended(.indigo, 0.4), 0.95),
        .stroke("M64 47C82 42 60 28 72 14", 5, .slate.blended(.indigo, 0.3), 0.9),
        .fill("M66 13C69 7 78 7 82 12L100 17L80 18C74 20 68 18 66 13Z", .sumi, 1.5),
        .stroke("M68 12C60 10 54 12 46 18", 1.5, .sumi, 1.8),
        .stroke("M14 65C28 56 44 54 60 58", 1.4, .sumi, 1.1)
    ])
}

extension EmakiStage {

    func paintAnimal(_ animal: EmakiAnimal, x: Double, y: Double, height h: Double, facing: Double) {
        let scale = h / 100, canvas = self.canvas, brush = self.brush
        let box = EmakiCanvas.Box(x0: x - h * 0.7, y0: y - h * 1.25, x1: x + h * 0.7, y1: y + h * 0.35)
        func draw(_ data: String, lineWidth: Double? = nil) {
            guard let path = EmakiSVGPath.path(data) else { return assertionFailure("unreadable animal path: \(data)") }
            brush.saveGState()
            brush.translateBy(x: x, y: y - h * animal.rise)
            brush.scaleBy(x: scale * facing, y: scale)
            brush.translateBy(x: -50, y: -100)
            brush.setLineCap(.round)
            brush.setLineJoin(.round)
            brush.setAlpha(1)
            brush.addPath(path)
            if let lineWidth {
                brush.setLineWidth(lineWidth)
                brush.strokePath()
            } else {
                brush.fillPath()
            }
            brush.restoreGState()
        }
        // Clear the paper under the body first, so hills behind do not show through.
        for case .fill(let data, _, _) in animal.strokes { draw(data) }
        canvas.wipe(EmakiPigment(0.95, 0.93, 0.88), 0.88, box)
        for stroke in animal.strokes {
            switch stroke {
            case .fill(let data, let pigment, let strength):
                draw(data)
                canvas.pool(pigment, strength, box)
            case .stroke(let data, let width, let pigment, let strength):
                draw(data, lineWidth: max(width, 0.8 / scale))
                canvas.pool(pigment, strength, box)
            case .lift(let data, let amount):
                draw(data)
                canvas.wipe(EmakiPigment(0.965, 0.95, 0.91), amount, box)
            case .liftLine(let data, let width, let amount):
                draw(data, lineWidth: width)
                canvas.wipe(EmakiPigment(0.86, 0.88, 0.78), amount, box)
            }
        }
    }
}
