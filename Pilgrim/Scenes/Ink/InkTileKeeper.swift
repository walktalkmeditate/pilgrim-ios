import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// The scroll of the walk that is on. Leaves the widget its pictures, a scene ahead of the walker, and says what each update shows.
///
/// It paints by itself and not in the studio, which rests during a walk. Used from the main thread.
final class InkTileKeeper {
    /// Also the name of the pictures.
    let walk: Int
    private let shelf: InkHomeShelf
    private let now: () -> Date
    /// Nobody looks at the app and the battery is low: then there is no painting, and the light stays as it is.
    private let isSaving: () -> Bool
    private let paint: @Sendable (InkScrollScene) -> CGImage?
    private var scroll: InkScroll
    private var place: CLLocationCoordinate2D?
    private var last: InkTile?
    private var work: Task<Void, Never>?
    /// All that this kind of walk may come to. In every light it is painted again, after what is needed first.
    private var needed: [Picture] = []

    init(
        walk: Int, isImperial: Bool, shelf: InkHomeShelf = .standard, now: @escaping () -> Date = Date.init,
        isSaving: @escaping () -> Bool = {
            ProcessInfo.processInfo.isLowPowerModeEnabled && MainActor.assumeIsolated { UIApplication.shared.applicationState == .background }
        },
        paint: @escaping @Sendable (InkScrollScene) -> CGImage? = { InkPainter.paint($0) }
    ) {
        (self.walk, self.shelf, self.now, self.isSaving, self.paint) = (walk, shelf, now, isSaving, paint)
        scroll = InkScroll(seed: walk, isImperial: isImperial)
    }

    /// Paints what every walk needs in the light it is now, while somebody still gets ready. `others` are walks whose pictures are still shown.
    func prepare(mode: WalkMode, near place: CLLocationCoordinate2D?, keeping others: Set<Int> = []) {
        self.place = place
        shelf.tidyScenes(keeping: others.union([walk]))
        let special: [Picture] = switch mode {
        case .wander: []
        case .honor: [.init(.gate)]
        case .seek: [.init(.clearing), .init(.clearing, isMisty: true)]
        }
        needed = ([.home, .tree, .water, .pines, .lantern] as [InkTile.Kind]).map { .init($0) } + special
        order(needed, light: light)
    }

    /// What the next update shows.
    func next(meters: Double, isMeditating: Bool, isSpeaking: Bool, seek: SeekGlanceState?, honor: HonorGlanceState?, near place: CLLocationCoordinate2D?) -> InkTile {
        self.place = place ?? self.place
        let tile = scroll.next(.init(meters: meters, isMeditating: isMeditating, isSpeaking: isSpeaking, seek: seek, honor: honor, sun: sun))
        // When nothing may be painted now, it is still missing with the next update.
        if tile.light != last?.light || tile.scene.kind != last?.scene.kind || tile.coming.kind != last?.coming.kind,
           order([.init(tile.scene.kind), .init(tile.coming.kind), .init(.water)] + ([tile.scene.kind, tile.coming.kind].contains(.clearing) ? [.init(.clearing, isMisty: true)] : []) + [.init(.home)] + needed, light: tile.light) {
            last = tile
        }
        return tile
    }

    func home() -> InkTile { scroll.home() }

    /// Another scene lies ready now, and an update soon rolls to it.
    var isWaiting: Bool { scroll.isWaiting }

    /// The walk is over. Pictures that are there stay as long as somebody shows them.
    func stop() {
        work?.cancel()
        work = nil
    }

    /// For tests.
    func finish() async { await work?.value }

    // MARK: - The hour

    private var sun: Double {
        // Before the phone knows where it is, the last walk's place is closer to the truth than the clock.
        let note = shelf.note
        guard let latitude = place?.latitude ?? note.latitude, let longitude = place?.longitude ?? note.longitude else { return EmakiAlmanac.sunByClock(at: now()) }
        return SolarHorizon.solarAltitude(date: now(), latitude: latitude, longitude: longitude)
    }

    private var light: InkHomeLight { InkHomeLight.closest(to: sun) ?? .day }

    // MARK: - Painting

    private struct Picture: Hashable, Sendable {
        var kind: InkTile.Kind
        var isMisty = false
        init(_ kind: InkTile.Kind, isMisty: Bool = false) { (self.kind, self.isMisty) = (kind, isMisty) }
    }

    /// The first one matters most, and what is there already is not painted twice. What was ordered before is let go. False when nothing may be
    /// painted now, and then whatever is being painted goes on.
    @discardableResult
    private func order(_ pictures: [Picture], light: InkHomeLight) -> Bool {
        guard shelf.folder != nil, !isSaving() else { return false }
        let note = shelf.note, papers = note.paper == note.darkPaper ? [note.paper] : [note.paper, note.darkPaper], date = now()
        let isSouthern = place.map { $0.latitude < 0 } ?? note.isSouthern, phase = LunarPhase.current(date: date)
        let moon = InkToday.Moon(lit: phase.illumination, isRightSide: phase.isWaxing != isSouthern), day = EmakiAlmanac.dayOfYear(LunationCalendar.lunation(containing: date), isSouthern: isSouthern)
        let (shelf, walk, paint, before) = (shelf, walk, paint, work)
        before?.cancel()
        work = Task.detached(priority: .utility) {
            await before?.value
            for name in papers {
                guard let paper = InkPaper(rawValue: name) else { continue }
                Self.figures(on: paper, shelf)
                for picture in pictures {
                    guard !Task.isCancelled, let url = shelf.scene(picture.kind, isMisty: picture.isMisty, name, light, of: walk) else { return }
                    if FileManager.default.fileExists(atPath: url.path) { continue }
                    guard let image = paint(InkScrollScene(kind: picture.kind, isMisty: picture.isMisty, paper: paper, light: light, dayOfYear: day, moon: moon)) else { continue }
                    Self.keep(image, as: .jpeg, at: url, shelf)
                }
            }
        }
        return true
    }

    /// The walker and the animals never change, so they are painted once.
    private static func figures(on paper: InkPaper, _ shelf: InkHomeShelf) {
        func isMissing(_ url: URL?) -> Bool { url.map { !FileManager.default.fileExists(atPath: $0.path) } ?? false }
        for isNight in [false, true] where !Task.isCancelled {
            if InkHomeShelf.Pose.all.contains(where: { isMissing(shelf.pose($0, paper.rawValue, isNight: isNight)) }),
               let walker = InkWalker.paint(on: paper, isNight: isNight), let greeting = InkWalker.paintGreeting(on: paper, isNight: isNight)?.last, let sitting = walker.last {
                for pose in InkHomeShelf.Pose.all {
                    let image = switch pose {
                    case .standing: walker[0]
                    case .step(let number): walker[number + 1]
                    case .sitting: sitting
                    case .greeting: greeting
                    }
                    keep(resized(image), as: .png, at: shelf.pose(pose, paper.rawValue, isNight: isNight), shelf)
                }
            }
            for visitor in InkTile.Visitor.allCases where isMissing(shelf.visitor(visitor, isNight: isNight)) {
                keep(resized(InkPainter.paint(visitor, isNight: isNight)), as: .png, at: shelf.visitor(visitor, isNight: isNight), shelf)
            }
        }
    }

    /// As large as they are seen on the sharpest phone. The system refuses a tile with larger ones.
    private static func resized(_ image: CGImage?) -> CGImage? {
        guard let image, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let wide = Int(Double(image.width) * 0.58), tall = Int(Double(image.height) * 0.58)
        guard let context = CGContext(
            data: nil, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: tall))
        return context.makeImage()
    }

    private static func keep(_ image: CGImage?, as type: UTType, at url: URL?, _ shelf: InkHomeShelf) {
        let data = NSMutableData()
        guard let image, let to = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(to) else { return }
        do { try shelf.keep(data as Data, at: url) } catch { print("[InkTileKeeper] \(error)") }
    }
}

extension InkPainter {
    /// 420 by 320, 200 high, with its feet at (210, 290). It looks toward whoever comes.
    static func paint(_ visitor: InkTile.Visitor, isNight: Bool) -> CGImage? {
        let animal: EmakiVisitor = switch visitor { case .hare: .hare; case .fox: .fox; case .deer: .deer; case .crane: .crane }
        return InkCutOut.image(.init(x0: 0, y0: 0, x1: 420, y1: 320), light: isNight ? EmakiPigment(0.86, 0.9, 0.96) : .one) { stage in
            stage.paintAnimal(animal.animal, x: 210, y: 290, height: 200, facing: -1)
        }
    }
}
