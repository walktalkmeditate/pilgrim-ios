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
            look()
            refresh()
        }
    }
    private(set) var quote = quote(for: .wander)
    private(set) var today: InkToday?
    /// What the painting on the screen shows, which may still be an hour or a choice ago. Nil while there is only paper.
    private(set) var shown: InkToday?
    /// What the clock and the bar take of the screen, in points.
    private(set) var clear: (top: Double, bottom: Double) = (0, 0)
    /// Windows from the top down, for each choice, all of them for the same land.
    private(set) var images: [WalkMode: [CGImage]] = [:]
    /// The walker by the light of Path, and by the light of the land.
    private(set) var walker: (here: [CGImage], below: [CGImage])?
    /// Somebody else walked in the last hour. Their light is at the far end of the trail.
    private(set) var isSomeoneOut = false
    /// A walk on this day in another year, and the lantern for it.
    private(set) var remembered: InkRemembered?
    private(set) var lantern: CGImage?

    @ObservationIgnored private var room: InkToday.Room?
    @ObservationIgnored private var paper: InkPaper?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var painted: InkToday?
    @ObservationIgnored private var figures: (paper: InkPaper, isNight: Bool)?
    @ObservationIgnored private var forgetting: AnyCancellable?
    private let journal: InkJournal
    private let studio: EmakiStudio
    private let now: () -> Date
    @ObservationIgnored private var lastElsewhere: Date?
    @ObservationIgnored private var lastOwn: Date?

    init(journal: InkJournal, studio: EmakiStudio = .shared, now: @escaping () -> Date = Date.init) {
        (self.journal, self.studio, self.now) = (journal, studio, now)
        forgetting = NotificationCenter.default.publisher(for: EmakiShelf.forgot, object: studio.shelf)
            .receive(on: DispatchQueue.main)
            // It may show the water of the walk that is gone.
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.forget() } }
        watch()
    }

    /// Looks again whenever the land became another: a walk more or less, photos seen, the walks read at last.
    private func watch() {
        withObservationTracking { _ = (journal.land, journal.state) } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.watch()
            }
        }
    }

    /// The quotes are broken for the middle of a page. Beside the moon they find their own lines.
    private static func quote(for mode: WalkMode) -> String { (mode.quotes.randomElement() ?? "").replacingOccurrences(of: "\n", with: " ") }

    private func forget() {
        rest()
        wipe()
    }

    /// Paper, until there is a painting again.
    private func wipe() {
        images = [:]
        painted = nil
        shown = nil
    }

    func use(_ paper: InkPaper) {
        guard paper != self.paper else { return }
        self.paper = paper
        // Words for a dark painting could not be read on the light one.
        wipe()
        recall()
        refresh()
    }

    /// Until the walks are read and today is painted, what Path showed last. Without it every start of the app begins with bare paper.
    private func recall() {
        guard shown == nil, let room, let paper, let last = studio.shelf.today(on: paper), last.today.room == room, last.today.mode == mode else { return }
        // What is still being painted is for the paper or the screen before.
        rest()
        images = [mode: last.windows]
        painted = last.today
        shown = last.today
        if walker == nil { walker = ([last.walker], [last.walker]) }
    }

    func keepClear(top: Double, bottom: Double) { if clear != (top, bottom) { clear = (top, bottom) } }

    func fit(_ room: InkToday.Room) {
        guard room != self.room else { return }
        self.room = room
        recall()
        refresh()
    }

    /// Looks at the hour, the moon and the walks again. Paints only when something is different.
    func refresh() {
        // While the walks are being read nobody knows yet where the trail goes on below.
        guard let room, let paper, journal.state != .opening, !studio.isResting else { return }
        // A walk is gone, and these are the walks from before.
        if let roll = journal.roll, roll.edition != studio.shelf.edition { return }
        let today = InkToday(of: journal.roll, on: journal.land, paper: paper, mode: mode, room: room, now: now())
        self.today = today
        remembered = InkRemembered(journal.roll?.book.walks ?? [], on: now())
        look(for: lastElsewhere)
        var same = painted
        same?.mode = mode
        // After a walk only one choice is left, and the others are painted again.
        let isLanternDue = remembered != nil && lantern == nil
        if same == today, work != nil || images.count == WalkMode.allCases.count && !isLanternDue { return }
        paint(today, isSame: same == today)
    }

    /// `walkedAt` is when anybody walked last, as the app hears it. The walker's own last walk is no company, and the app hears
    /// of it before the land has it, so `own` may say when it ended.
    func look(for walkedAt: Date?, own: Date? = nil) {
        lastElsewhere = walkedAt
        lastOwn = [lastOwn, own, journal.roll?.book.walks.last?.end].compactMap(\.self).max()
        let own = lastOwn
        isSomeoneOut = walkedAt.map { there in
            let ago = now().timeIntervalSince(there)
            return ago > -600 && ago < 3600 && own.map { abs(there.timeIntervalSince($0)) > 600 } ?? true
        } ?? false
    }

    func rest() {
        guard work != nil else { return }
        work?.cancel()
        work = nil
        // Or nobody would know that the rest was never painted.
        painted = nil
    }

    /// For the length of a walk, only what will be seen first afterward.
    func shrink() {
        rest()
        images = images.filter { $0.key == mode }
    }

    private func look() {
        guard images[mode] != nil else { return }
        shown = painted ?? shown
        shown?.mode = mode
    }

    private func paint(_ today: InkToday, isSame: Bool) {
        work?.cancel()
        painted = today
        let edition = studio.shelf.edition
        work = Task { [weak self] in
            guard await self?.paintWalker(for: today) == true else { return self?.giveUp() ?? () }
            // What is chosen first, and the others for when they are.
            for mode in [today.mode] + WalkMode.allCases.filter({ $0 != today.mode }) where !(isSame && self?.images[mode] != nil) {
                var chosen = today
                chosen.mode = mode
                guard let windows = await self?.windows(of: chosen) else { return self?.giveUp() ?? () }
                guard !Task.isCancelled else { return }
                self?.images[mode] = windows
                if mode == self?.mode { self?.look() }
                // The app always begins with this choice.
                if mode == .wander, let walker = self?.walker?.here.first {
                    await self?.studio.keep(.init(today: chosen, windows: windows, walker: walker), edition: edition)
                }
            }
            if self?.remembered != nil, self?.lantern == nil {
                let lantern = await self?.studio.lantern(isDark: today.isDarkBelow)
                guard !Task.isCancelled else { return }
                self?.lantern = lantern
            }
            self?.work = nil
        }
    }

    /// It could not be painted, or a walk began. The next look tries again.
    private func giveUp() {
        guard !Task.isCancelled else { return }
        rest()
    }

    private func paintWalker(for today: InkToday) async -> Bool {
        let isNight = today.night > 0.5
        if let figures, figures == (today.paper, isNight) { return true }
        guard let below = await studio.walker(on: today.paper, isNight: false),
              let here = isNight ? await studio.walker(on: today.paper, isNight: true) : below else { return false }
        // Without it they only keep their hat on.
        let greeting = await studio.greeting(on: today.paper, isNight: false) ?? []
        guard !Task.isCancelled else { return false }
        // Only in the Journal can they be held.
        walker = (here, below + greeting)
        lantern = nil
        figures = (today.paper, isNight)
        return true
    }

    private func windows(of today: InkToday) async -> [CGImage]? {
        var windows: [CGImage] = []
        while windows.count < today.windowCount {
            guard !Task.isCancelled, let image = await studio.image(of: today, window: windows.count) else { return nil }
            windows.append(image)
        }
        return windows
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
            landHeight: land?.height ?? 0, passes: land?.lastPasses ?? [], weather: roll?.book.walks.last.flatMap { Weather(of: $0, at: now) })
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

extension InkToday.Weather {
    /// It stays for a day after the walk.
    init?(of walk: EmakiWalk, at now: Date) {
        guard (0..<86400).contains(now.timeIntervalSince(walk.end)) else { return nil }
        switch walk.condition {
        case .lightRain, .heavyRain, .thunderstorm: self = .rain
        case .snow: self = .snow
        case .fog, .haze: self = .mist
        case .clear, .partlyCloudy, .overcast, .wind, nil: return nil
        }
    }
}

/// A walk on this day in an earlier year.
struct InkRemembered: Equatable {
    let walk: UUID
    let years: Int
    let intention: String?

    /// The latest year, and on that day the walk with words, or else the longest.
    init?(_ walks: [EmakiWalk], on now: Date, calendar: Calendar = InkYear.calendar) {
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        guard let year = today.year else { return nil }
        // In most years there is no 29 February, and the walks of that day are remembered on the last one.
        let isLastOfFebruary = today.month == 2 && today.day == 28 && calendar.range(of: .day, in: .month, for: now)?.count == 28
        let found = walks.compactMap { walk -> (walk: EmakiWalk, years: Int)? in
            guard !walk.isReleased else { return nil }
            let day = calendar.dateComponents([.year, .month, .day], from: walk.start)
            guard let then = day.year, then < year, day.month == today.month, day.day == today.day || isLastOfFebruary && day.day == 29 else { return nil }
            return (walk, year - then)
        }
        guard let best = found.max(by: { ($1.years, $0.walk.intention == nil ? 0 : 1, $0.walk.km) < ($0.years, $1.walk.intention == nil ? 0 : 1, $1.walk.km) })
        else { return nil }
        (walk, years, intention) = (best.walk.id, best.years, best.walk.intention)
    }

    var words: String { years == 1 ? "A year ago today" : "\(years) years ago today" }
}
