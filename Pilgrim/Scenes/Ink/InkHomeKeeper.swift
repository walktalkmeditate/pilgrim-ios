import Combine
import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import WidgetKit

/// Leaves the widget what it needs: the land in its lights, the walker, and a note. Paints only what is missing, one picture at a
/// time while the app is open, so that a visit that is cut short is not for nothing.
@MainActor
final class InkHomeKeeper {
    private let shelf: InkHomeShelf
    private let studio: EmakiStudio
    private let now: () -> Date
    /// The sizes that are on the home screen.
    private let sizes: () async -> Set<InkHomeSize>
    private let reload: () -> Void
    private var work: Task<Void, Never>?
    private var forgetting: AnyCancellable?

    init(
        shelf: InkHomeShelf = .standard, studio: EmakiStudio = .shared, now: @escaping () -> Date = Date.init,
        sizes: @escaping () async -> Set<InkHomeSize> = InkHomeKeeper.shown, reload: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        (self.shelf, self.studio, self.now, self.sizes, self.reload) = (shelf, studio, now, sizes, reload)
        // The widget was drawn hours ahead, and would show the walk that is gone until then.
        forgetting = NotificationCenter.default.publisher(for: EmakiShelf.forgot, object: studio.shelf).receive(on: DispatchQueue.main).sink { _ in reload() }
    }

    /// With Ink off the widget has the land that comes with the app, at once. The sun and the moon over it are those of the last walk, whose
    /// place is as rough as with Ink on. Nil when that walk has none, and then the one before it still counts.
    func turnOff(isSouthern: Bool, near place: CLLocationCoordinate2D?) {
        work?.cancel()
        work = nil
        var note = shelf.note
        (note.isOn, note.isSouthern) = (false, isSouthern)
        if let place { (note.latitude, note.longitude) = (place.latitude.rounded(), place.longitude.rounded()) }
        guard note != shelf.note else { return }
        shelf.note = note
        reload()
    }

    /// The walker is with their person until `isOn` ends.
    func walk(_ isOn: Bool) {
        let since = isOn ? shelf.note.walkingSince ?? now() : nil
        guard shelf.note.walkingSince != since else { return }
        shelf.note.walkingSince = since
        reload()
    }

    /// Somebody is about to add the widget.
    func ask() { if !shelf.note.isAsked { shelf.note.isAsked = true } }

    /// `papers` are those by day and with the phone in the dark.
    func refresh(_ roll: EmakiRoll, on land: InkLand, papers: (InkPaper, InkPaper)) {
        // A walk is gone, and these are the walks from before.
        guard roll.edition == studio.shelf.edition else { return }
        work?.cancel()
        work = Task { [weak self] in await self?.paint(roll, on: land, papers: papers) }
    }

    /// For tests, and for whoever waits until all is there.
    func finish() async { await work?.value }

    private func paint(_ roll: EmakiRoll, on land: InkLand, papers: (InkPaper, InkPaper)) async {
        let scene = InkHomeScene.Land(of: roll, on: land, now: now()), key = scene.key, all = papers.0 == papers.1 ? [papers.0] : [papers.0, papers.1]
        guard await figures(on: all) else { return }
        let shown = shelf.note.isAsked ? Set(InkHomeSize.here) : await sizes(), last = roll.book.walks.last { $0.latitude != nil }
        var isNoted = false, isPainted = false
        // The light it is now first, so that the widget changes over soon.
        let light = InkHomeLight.closest(to: InkToday.sun(at: now(), last)) ?? .day
        for light in [light] + InkHomeLight.allCases.filter({ $0 != light }) {
            for paper in all {
                // For a size that nobody has put on the home screen yet, day and night are enough to begin with.
                for size in InkHomeSize.here where shown.contains(size) || light == .day || light == .night {
                    guard !Task.isCancelled else { return }
                    let url = shelf.picture(size, paper.rawValue, light, land: key)
                    if let url, FileManager.default.fileExists(atPath: url.path) { continue }
                    let image = await studio.image(of: InkHomeScene(land: scene, size: size, paper: paper, light: light))
                    guard let image, !Task.isCancelled, roll.edition == studio.shelf.edition else { return }
                    studio.shelf.unlessForgotten(since: roll.edition) { keep(image, as: .jpeg, at: url) }
                    isPainted = true
                }
            }
            // From the first light on there is something to show in every size that is on the home screen.
            if !isNoted, shown.isEmpty ? light == .day || light == .night : true {
                note(roll, last, papers, key, scene)
                isNoted = true
            }
        }
        shelf.tidy(keeping: key)
        if isPainted { reload() }
    }

    private func note(_ roll: EmakiRoll, _ last: EmakiWalk?, _ papers: (InkPaper, InkPaper), _ key: String, _ scene: InkHomeScene.Land) {
        var note = shelf.note
        let before = note
        (note.isOn, note.paper, note.darkPaper, note.land) = (true, papers.0.rawValue, papers.1.rawValue, key)
        note.hasWater = scene.water != nil
        note.mirrors = Dictionary(uniqueKeysWithValues: InkHomeSize.here.compactMap { size in scene.mirror(in: size).map { (size.rawValue, $0) } })
        (note.latitude, note.longitude) = (last?.latitude?.rounded(), last?.longitude?.rounded())
        note.isSouthern = last?.latitude.map { $0 < 0 } ?? (Hemisphere.current == .southern)
        note.lanterns = Self.lanterns(roll.book.walks, from: now())
        guard note != before else { return }
        studio.shelf.unlessForgotten(since: roll.edition) { shelf.note = note }
        reload()
    }

    /// The coming two months. By then the app has been open again, or the widget is just without lanterns.
    static func lanterns(_ walks: [EmakiWalk], from now: Date, calendar: Calendar = InkYear.calendar) -> [String: UUID] {
        var lanterns: [String: UUID] = [:]
        for ahead in 0..<60 {
            guard let day = calendar.date(byAdding: .day, value: ahead, to: now), let found = InkRemembered(walks, on: day, calendar: calendar) else { continue }
            let parts = calendar.dateComponents([.month, .day], from: day)
            lanterns[InkHomeMoment.day(parts.month ?? 0, parts.day ?? 0)] = found.walk
        }
        return lanterns
    }

    /// The walker, their lantern and the moon. They never change, so they are painted once for each paper.
    private func figures(on papers: [InkPaper]) async -> Bool {
        if let url = shelf.moon, !FileManager.default.fileExists(atPath: url.path) {
            guard let moon = await studio.wholeMoon(), !Task.isCancelled else { return false }
            keep(moon, as: .png, at: url)
        }
        if let url = shelf.mirror, !FileManager.default.fileExists(atPath: url.path) {
            guard let mirror = await studio.mirror(), !Task.isCancelled else { return false }
            keep(mirror, as: .png, at: url)
        }
        for paper in papers {
            for isNight in [false, true] {
                let wanted = InkHomeShelf.Figure.allCases.compactMap { shelf.figure($0, paper.rawValue, isNight: isNight) }
                guard wanted.contains(where: { !FileManager.default.fileExists(atPath: $0.path) }) else { continue }
                guard let walker = await studio.walker(on: paper, isNight: isNight), let standing = walker.first, let sitting = walker.last,
                      let lantern = await studio.lantern(isDark: paper != .light || isNight), !Task.isCancelled else { return false }
                keep(standing, as: .png, at: shelf.figure(.standing, paper.rawValue, isNight: isNight))
                keep(sitting, as: .png, at: shelf.figure(.sitting, paper.rawValue, isNight: isNight))
                keep(lantern, as: .png, at: shelf.figure(.lantern, paper.rawValue, isNight: isNight))
            }
        }
        return true
    }

    private func keep(_ image: CGImage, as type: UTType, at url: URL?) {
        let data = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(to) else { return }
        do { try shelf.keep(data as Data, at: url) } catch { print("[InkHomeKeeper] \(error)") }
    }

    nonisolated static func shown() async -> Set<InkHomeSize> {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                let widgets = (try? result.get()) ?? []
                continuation.resume(returning: Set(widgets.compactMap { widget in
                    switch widget.family {
                    case .systemSmall: .small
                    case .systemMedium: .medium
                    case .systemLarge: .large
                    default: if #available(iOS 27.0, *), widget.family == .systemExtraLargePortrait { .page } else { nil }
                    }
                }))
            }
        }
    }
}
