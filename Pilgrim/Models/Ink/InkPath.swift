import Foundation
import CoreGraphics
import Observation
import Combine

/// Path with Ink on: what is chosen there, and its painting for the hour it is.
@MainActor @Observable
final class InkPath {
    var mode = WalkMode.wander {
        didSet {
            guard mode != oldValue else { return }
            quote = Self.quote(for: mode)
            refresh()
        }
    }
    private(set) var quote = quote(for: .wander)
    private(set) var today: InkToday?
    /// Windows from the top down, for each choice, all of them for the same land.
    private(set) var images: [WalkMode: [CGImage]] = [:]
    /// The walker by the light of Path, and by the light of the land.
    private(set) var walker: (here: [CGImage], below: [CGImage])?

    @ObservationIgnored private var room: InkToday.Room?
    @ObservationIgnored private var paper: InkPaper?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var painted: InkToday?
    @ObservationIgnored private var figures: (paper: InkPaper, isNight: Bool)?
    @ObservationIgnored private var forgetting: AnyCancellable?
    private let journal: InkJournal
    private let studio: EmakiStudio
    private let now: () -> Date

    init(journal: InkJournal, studio: EmakiStudio = .shared, now: @escaping () -> Date = Date.init) {
        (self.journal, self.studio, self.now) = (journal, studio, now)
        forgetting = NotificationCenter.default.publisher(for: EmakiShelf.forgot, object: studio.shelf)
            .receive(on: DispatchQueue.main)
            // It may show the water of the walk that is gone.
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.forget() } }
    }

    /// The quotes are broken for the middle of a page. Beside the moon they find their own lines.
    private static func quote(for mode: WalkMode) -> String { (mode.quotes.randomElement() ?? "").replacingOccurrences(of: "\n", with: " ") }

    private func forget() {
        images = [:]
        painted = nil
        rest()
    }

    func use(_ paper: InkPaper) {
        self.paper = paper
        refresh()
    }

    func fit(_ room: InkToday.Room) {
        guard room != self.room else { return }
        self.room = room
        refresh()
    }

    /// Looks at the hour, the moon and the walks again. Paints only when something is different.
    func refresh() {
        // While the walks are being read nobody knows yet where the trail goes on below.
        guard let room, let paper, journal.state != .opening else { return }
        let today = InkToday(of: journal.roll, on: journal.land, paper: paper, mode: mode, room: room, now: now())
        self.today = today
        var same = painted
        same?.mode = mode
        if same == today, images[mode] != nil || work != nil { return }
        paint(today)
    }

    func rest() {
        work?.cancel()
        work = nil
    }

    private func paint(_ today: InkToday) {
        work?.cancel()
        painted = today
        work = Task { [weak self] in
            await self?.paintWalker(for: today)
            // What is chosen first, and the others for when they are.
            for mode in [today.mode] + WalkMode.allCases.filter({ $0 != today.mode }) {
                var chosen = today
                chosen.mode = mode
                guard let windows = await self?.windows(of: chosen), !Task.isCancelled else { return }
                self?.images[mode] = windows
            }
            self?.work = nil
        }
    }

    private func paintWalker(for today: InkToday) async {
        let isNight = today.night > 0.5
        if let figures, figures == (today.paper, isNight) { return }
        guard let below = await studio.walker(on: today.paper, isNight: false),
              let here = isNight ? await studio.walker(on: today.paper, isNight: true) : below, !Task.isCancelled else { return }
        walker = (here, below)
        figures = (today.paper, isNight)
    }

    /// While a walk is on nothing is painted, so this waits for its end. Nil when it cannot be painted.
    private func windows(of today: InkToday) async -> [CGImage]? {
        var windows: [CGImage] = []
        while windows.count < today.windowCount, !Task.isCancelled {
            if let image = await studio.image(of: today, window: windows.count) {
                windows.append(image)
            } else {
                guard studio.isResting else { return nil }
                try? await Task.sleep(for: .seconds(2))
            }
        }
        return Task.isCancelled ? nil : windows
    }
}

extension InkToday {
    /// Without walks, or when they could not be read, it is this hour over bare land.
    init(of roll: EmakiRoll?, on land: InkLand?, paper: InkPaper, mode: WalkMode, room: Room, now: Date) {
        let lunation = LunationCalendar.lunation(containing: now), phase = LunarPhase.current(date: now), last = roll?.book.walks.last { $0.latitude != nil }
        let isSouthern = land?.moons.last?.isSouthern ?? last?.latitude.map { $0 < 0 } ?? (Hemisphere.current == .southern)
        let here = land?.moons.last.map { moon in land?.places.filter { $0.moon == moon.index } ?? [] } ?? []
        let water = here.filter(\.hasWater).max { $0.walk.km < $1.walk.km }
        self.init(
            paper: paper, mode: mode, room: room,
            dayOfYear: EmakiAlmanac.dayOfYear(lunation, isSouthern: isSouthern),
            // In steps, or it would be another painting every minute.
            sunElevation: (Self.sun(at: now, last) / 2).rounded() * 2,
            moon: Moon(lit: (phase.illumination * 20).rounded() / 20, isRightSide: phase.isWaxing != isSouthern),
            water: water.map { EmakiBook.painted($0.walk, at: 0, sun: 12) { _ in nil } },
            marks: here.reversed().lazy.compactMap { place in place.trace.map { Mark(trace: $0, seed: InkLand.seed(of: place.walk)) } }.prefix(2).map { $0 },
            landHeight: land?.height ?? 0, passes: land?.lastPasses ?? [])
    }

    /// Where the last walk was, or by the clock when no walk has a place. After a journey the last walk may be on the other side
    /// of the world, and then its season holds but the hour is the phone's.
    static func sun(at now: Date, _ last: EmakiWalk?, zone: TimeZone = .current) -> Double {
        guard let latitude = last?.latitude, let longitude = last?.longitude else { return EmakiAlmanac.sunByClock(at: now) }
        let clock = (Double(zone.secondsFromGMT(for: now)) - zone.daylightSavingTimeOffset(for: now)) / 240
        let apart = abs((longitude - clock + 540).truncatingRemainder(dividingBy: 360) - 180)
        return SolarHorizon.solarAltitude(date: now, latitude: latitude, longitude: apart > 40 ? clock : longitude)
    }
}
