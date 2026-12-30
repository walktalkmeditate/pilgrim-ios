import CoreGraphics
import Foundation
import Observation

/// Where somebody sits with Ink on: which water, and its painting for the hour it is.
@MainActor @Observable
final class InkSittingPlace {
    /// Known before anything is painted, because the breath needs a place at once.
    private(set) var sitting: InkSitting?
    private(set) var image: CGImage?
    private(set) var walker: CGImage?
    private(set) var moon: CGImage?
    /// The walk whose water this is. Nil at the pond.
    private(set) var walkedAt: Date?

    /// The least time between two paintings while the light changes.
    static let patience = 600.0

    @ObservationIgnored private var last: EmakiWalk?
    @ObservationIgnored private var isSouthern = false
    @ObservationIgnored private var route: [[Double]]?
    @ObservationIgnored private var paintedAt = Date.distantPast
    @ObservationIgnored private var isPainting = false
    @ObservationIgnored private var isRead = false
    private struct Sheet: Equatable { let paper: InkPaper, tall: Double }
    /// What was asked for last. A painting for anything else comes too late.
    @ObservationIgnored private var wanted: Sheet?
    private let here: (latitude: Double, longitude: Double)?
    private let studio: EmakiStudio
    private let now: () -> Date
    private let pause: (Double) async throws -> Void

    init(
        near here: (latitude: Double, longitude: Double)?, studio: EmakiStudio = .shared, now: @escaping () -> Date = Date.init,
        pause: @escaping (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        (self.here, self.studio, self.now, self.pause) = (here, studio, now, pause)
    }

    /// How long the evening takes to go over into the next painting.
    static let fading = 60.0
    /// The words change with the land they stand on, and not before it has.
    private(set) var isDark = false
    private(set) var isDarkAbove = false

    func open(on paper: InkPaper, tall: Double) async {
        guard wanted != Sheet(paper: paper, tall: tall) || image == nil else { return }
        wanted = Sheet(paper: paper, tall: tall)
        // On another paper it is another painting, and the words are already in another color.
        image = nil
        (isDark, isDarkAbove) = (paper != .light, paper != .light)
        if sitting == nil {
            let first = place(on: paper, tall: tall)
            sitting = first
            // The breath begins at once, on paper.
            moon = await studio.figures(for: first)?.moon
        }
        // Cut short, it is read again for the next sheet, or somebody with many lakes would sit by the pond.
        if !isRead {
            do {
                let walks = try await studio.open(now: now(), evenResting: true).book.walks, water = InkSitting.water(of: walks, near: here)
                (last, route, walkedAt, isRead) = (walks.last { $0.latitude != nil }, water?.line?.route, water?.start, true)
            } catch is CancellationError {
                return
            } catch {
                print("[InkSittingPlace] \(error)")
            }
        }
        await paint(place(on: paper, tall: tall))
    }

    /// Whether the light is another by now. Asked once a minute.
    func look() async {
        guard let sitting, image != nil, !isPainting, now().timeIntervalSince(paintedAt) >= Self.patience else { return }
        let next = place(on: sitting.paper, tall: sitting.tall)
        if next.isAnotherLight(than: sitting) { await paint(next) }
    }

    private func paint(_ next: InkSitting) async {
        isPainting = true
        defer { isPainting = false }
        sitting = image == nil ? next : sitting
        guard let painted = await studio.image(of: next), let figures = await studio.figures(for: next), !Task.isCancelled,
              wanted == Sheet(paper: next.paper, tall: next.tall) else { return }
        let isFirst = image == nil
        (sitting, image, walker, moon, paintedAt) = (next, painted, figures.walker, figures.moon, now())
        if !isFirst { try? await pause(Self.fading / 2) }
        guard sitting == next else { return }
        (isDark, isDarkAbove) = (next.land.isDarkBelow, next.land.isDarkAbove)
    }

    private func place(on paper: InkPaper, tall: Double) -> InkSitting {
        let now = now(), latitude = here?.latitude ?? last?.latitude, isSouthern = latitude.map { $0 < 0 } ?? (Hemisphere.current == .southern)
        let sun = here.map { SolarHorizon.solarAltitude(date: now, latitude: $0.latitude, longitude: $0.longitude) } ?? InkToday.sun(at: now, last)
        return InkSitting(
            paper: paper, tall: tall, dayOfYear: EmakiAlmanac.dayOfYear(LunationCalendar.lunation(containing: now), isSouthern: isSouthern),
            sunElevation: sun.rounded(), route: route)
    }
}
