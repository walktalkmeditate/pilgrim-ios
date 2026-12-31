import CoreGraphics
import Foundation

extension InkPainter {
    /// Slow enough that callers must stay off the main thread. Nil when it could not be painted whole.
    static func paint(_ sitting: InkSitting) -> CGImage? {
        let width = EmakiCanvas.width, height = Int(sitting.tall)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let sheet = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        for window in 0..<sitting.windowCount {
            guard let image = paint(sitting, window: window) else { return nil }
            sheet.draw(image, in: CGRect(x: 0, y: height - (window + 1) * EmakiCanvas.height, width: width, height: EmakiCanvas.height))
        }
        return sheet.makeImage()
    }

    private static func paint(_ sitting: InkSitting, window: Int) -> CGImage? {
        guard let stage = stage() else { return nil }
        let today = sitting.land, canvas = stage.canvas, isDark = today.paper != .light, land = ground(of: today)
        canvas.paper = paper
        canvas.damp = 1
        canvas.isWindow = true
        canvas.top = Double(window) * EmakiCanvas.h
        canvas.fill(paper)
        stage.ground = .on(day: today.dayOfYear)
        canvas.paintSky(of: today)
        paintMountains(of: today, on: stage)
        canvas.darken(today)
        let place = sitting.place, y = place.y - canvas.top, snow = today.hasSnow ? 0.38 : 0
        if y > -400, y < EmakiCanvas.h + 400 {
            stage.veiled(isDark || today.night > 0.5 ? nightWater : land) {
                stage.paintLake(sitting.water, x: place.x, y: y, width: place.width, tilt: place.tilt, depth: 0.62, tone: isDark ? 0.75 : 0.95)
            }
        }
        stage.veiled(land) {
            for (x, width, height, down, seed) in [(960.0, 420.0, 90.0, -20.0, 11.1), (90, 560, 110, 55, 4.2), (620, 520, 100, 340, 6.6), (200, 520, 100, 540, 9.9)] {
                paintRidge(
                    x, width, height, base: sitting.seat.y + down, seed: seed, tone: 0.34, sharp: 0.45, mist: 1.05, snow: snow, on: stage)
            }
        }
        return canvas.image()
    }

    /// The moon as it lies on the water, with its broken light below it. A picture with nothing behind it, to be cut into strips.
    static func reflection() -> CGImage? {
        let everywhere = EmakiLake(outline: [], x: 500, y: 500, width: 0, tilt: 1, scale: 1) { _, _ in true }
        return InkCutOut.image(.init(x0: 500 - reflected.width / 2, y0: 500 - reflected.middle, x1: 500 + reflected.width / 2, y1: 500 - reflected.middle + reflected.height)) {
            $0.paintMoon(in: everywhere, scale: reflected.radius / 58)
        }
    }

    /// How large the moon is in that picture, and where its middle lies.
    static let reflected = (width: 420.0, height: 520.0, radius: 122.0, middle: 130.0)
}
