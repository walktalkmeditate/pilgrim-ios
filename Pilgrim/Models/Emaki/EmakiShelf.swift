import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Keeps pictures, photo colors and the ledger on disk, and forgets them when a walk goes.
/// A picture holds the shapes of routes, so it is as private as they are.
final class EmakiShelf: @unchecked Sendable {
    /// Posted by a shelf once something is forgotten, because a screen may still show it.
    static let forgot = Notification.Name("emakiShelfForgot")

    static let standard = EmakiShelf(folder: URL.cachesDirectory.appending(path: "Emaki"), ledgerFile: .standard, home: .standard)

    let folder: URL
    let ledgerFile: EmakiLedgerFile
    /// The home screen shows the same routes.
    let home: InkHomeShelf?
    private let lock = NSLock()
    private var forgettings = 0
    private var isForgetting = false

    init(folder: URL, ledgerFile: EmakiLedgerFile, home: InkHomeShelf? = nil) {
        self.home = home
        self.folder = folder
        self.ledgerFile = ledgerFile
    }

    /// Goes up whenever something is forgotten. Work begun in an earlier edition may still hold it, so it is not kept.
    var edition: Int { lock.withLock { forgettings } }

    /// Changes with anything that would change the picture. Nil when the composition cannot be painted.
    static func key(_ composition: some Encodable, brush: Int) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(composition) else { return nil }
        return "\(brush)-" + SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Pictures

    func painting(of moon: Int, key: String) -> EmakiPainting? {
        guard let data = try? Data(contentsOf: file(moon, key)), data.count > EmakiOwnerMap.byteCount,
              let owners = EmakiOwnerMap(data.prefix(EmakiOwnerMap.byteCount)),
              let source = CGImageSourceCreateWithData(data.dropFirst(EmakiOwnerMap.byteCount) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return EmakiPainting(image: image, owners: owners)
    }

    func keep(_ painting: EmakiPainting, of moon: Int, key: String, edition: Int) {
        guard let picture = Self.encoded(painting.image) else { return }
        write(painting.owners.data + picture, to: file(moon, key), edition: edition) { self.removePictures(of: [moon]) }
    }

    private func file(_ moon: Int, _ key: String) -> URL { folder.appending(path: "\(moon)_\(key)") }

    private static func encoded(_ image: CGImage, as type: UTType = .heic) -> Data? {
        let data = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(to) ? data as Data : nil
    }

    // MARK: - Pages of the Journal

    private var pagesFolder: URL { folder.appending(path: "Ink") }

    private func file(_ page: InkPage, _ key: String) -> URL { pagesFolder.appending(path: "\(page.number)_\(page.paper.rawValue)_\(key)") }

    /// Changes with anything that would change the page.
    static func key(_ page: InkPage) -> String? { key(page, brush: InkPainter.brush) }

    func hasPage(_ page: InkPage, key: String) -> Bool { FileManager.default.fileExists(atPath: file(page, key).path) }

    func image(of page: InkPage, key: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file(page, key) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// Takes the place of whatever this page looked like before on the same paper. The other papers are kept, or a phone that
    /// goes dark in the evening would paint everything twice a day.
    func keep(_ image: CGImage, of page: InkPage, key: String, edition: Int) {
        guard let picture = Self.encoded(image, as: .jpeg) else { return }
        write(picture, to: file(page, key), edition: edition) { self.removePages { $0 == page.number && $1 == page.paper.rawValue } }
    }

    /// The land got shorter, or the pages above were painted for more walks than there are.
    func removePages(from count: Int) { lock.withLock { removePages { number, _ in number >= count } } }

    private func removePages(where isGone: (_ number: Int, _ paper: String) -> Bool) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: pagesFolder.path)) ?? [] {
            let parts = name.split(separator: "_")
            guard parts.count == 3, let number = Int(parts[0]), isGone(number, String(parts[1])) else { continue }
            remove(pagesFolder.appending(path: name))
        }
    }

    // MARK: - Path

    /// Path's last painting on one paper.
    struct Today {
        let today: InkToday
        let windows: [CGImage]
        /// Standing, by the light of Path.
        let walker: CGImage
    }

    /// In one file, so that none of it can be from another hour.
    private struct TodayFile: Codable {
        let brush: Int
        let today: InkToday
        let windows: [Data]
        let walker: Data
    }

    /// With the pages, because it shows the same walks and must go when they go.
    private func todayFile(_ paper: InkPaper) -> URL { pagesFolder.appending(path: "today_\(paper.rawValue)") }

    func today(on paper: InkPaper) -> Today? {
        guard let data = try? Data(contentsOf: todayFile(paper)), let file = try? PropertyListDecoder().decode(TodayFile.self, from: data),
              file.brush == InkPainter.brush, let walker = Self.decoded(file.walker) else { return nil }
        let windows = file.windows.compactMap(Self.decoded)
        return windows.count == file.windows.count ? Today(today: file.today, windows: windows, walker: walker) : nil
    }

    func keep(_ today: Today, edition: Int) {
        // The last window ends in nothing, and the walker has nothing around them.
        let windows = today.windows.compactMap { Self.encoded($0) }, encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard windows.count == today.windows.count, let walker = Self.encoded(today.walker, as: .png),
              let data = try? encoder.encode(TodayFile(brush: InkPainter.brush, today: today.today, windows: windows, walker: walker)) else { return }
        write(data, to: todayFile(today.today.paper), edition: edition)
    }

    private static func decoded(_ data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil)
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
    }

    // MARK: - Photo colors

    private var colorsFile: URL { folder.appending(path: "colors.json") }

    /// By photo identifier. Kept because a photo that has moved to iCloud can no longer be read.
    func colors() -> [String: [[Double]]] {
        guard let data = try? Data(contentsOf: colorsFile) else { return [:] }
        return (try? JSONDecoder().decode([String: [[Double]]].self, from: data)) ?? [:]
    }

    func keep(_ colors: [String: [[Double]]], edition: Int) {
        guard let data = try? JSONEncoder().encode(colors) else { return }
        write(data, to: colorsFile, edition: edition)
    }

    // MARK: - Routes

    private struct RoutesFile: Codable {
        struct Route: Codable {
            let id: UUID
            let start, end: Date
            let latitude, longitude: Double?
            /// Nil when the walk was too short to draw.
            let line: EmakiLine.Numbers?
        }

        let version: Int
        let routes: [Route]
    }

    private var routesFile: URL { folder.appending(path: "routes") }

    /// What the paintings need of each route. Without it every start would read every point of every walk.
    func routes() -> [UUID: EmakiWalk] {
        guard let data = try? Data(contentsOf: routesFile), let file = try? PropertyListDecoder().decode(RoutesFile.self, from: data),
              file.version == EmakiLine.version else { return [:] }
        let walks = file.routes.compactMap { route -> EmakiWalk? in
            let line = route.line.flatMap { EmakiLine($0) }
            // It was kept with a line, so without one it is broken.
            guard line != nil || route.line == nil else { return nil }
            return EmakiWalk(id: route.id, start: route.start, end: route.end, latitude: route.latitude, longitude: route.longitude, line: line)
        }
        return Dictionary(walks.map { ($0.id, $0) }) { first, _ in first }
    }

    func keep(routes walks: [EmakiWalk], edition: Int) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let routes = walks.map {
            RoutesFile.Route(id: $0.id, start: $0.start, end: $0.end, latitude: $0.latitude, longitude: $0.longitude, line: $0.line?.numbers)
        }
        guard let data = try? encoder.encode(RoutesFile(version: EmakiLine.version, routes: routes)) else { return }
        write(data, to: routesFile, edition: edition, if: { !self.isForgetting })
    }

    // MARK: - Pictures to share

    /// Where a picture waits for the share sheet, so that it is forgotten with the others. Nil when it could not be written.
    func share(_ png: Data, named name: String, edition: Int) -> URL? {
        let url = folder.appending(path: "Shared/\(name).png")
        return write(png, to: url, edition: edition) ? url : nil
    }

    private var films: URL { folder.appending(path: "Films") }

    /// Where a film is written. One that was left half finished goes now, and all of them when a walk is forgotten.
    func placeForFilm() -> URL {
        lock.withLock {
            remove(films)
            attempt { try FileManager.default.createDirectory(at: films, withIntermediateDirectories: true) }
        }
        return films.appending(path: "\(UUID().uuidString).mp4")
    }

    /// Takes a film that was written elsewhere in the meantime. Nil when a walk has gone since then, and the film with it.
    func share(film: URL, named name: String, edition: Int) -> URL? {
        let url = folder.appending(path: "Shared/\(name).mp4")
        return lock.withLock {
            guard edition == forgettings else {
                remove(film)
                return nil
            }
            let isThere = attempt {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                remove(url)
                try FileManager.default.moveItem(at: film, to: url)
            }
            return isThere ? url : nil
        }
    }

    // MARK: - Ledger

    func ledger() -> EmakiLedger { ledgerFile.read() }

    func keep(_ ledger: EmakiLedger, edition: Int) {
        lock.withLock {
            guard edition == forgettings else { return }
            attempt { try ledgerFile.write(ledger) }
        }
    }

    // MARK: - Forgetting

    /// For what is kept elsewhere and shows the same walks. Nothing can be forgotten while it is written.
    func unlessForgotten(since edition: Int, _ write: () -> Void) { lock.withLock { if edition == forgettings { write() } } }

    /// Call it before walks go from the database. Should the app end before `forget`, their routes would be back at the next start, and no
    /// reading that is still on its way may keep them again. At worst all are read once more.
    func willForget() {
        lock.withLock {
            isForgetting = true
            remove(routesFile)
        }
    }

    /// Call it once the database no longer has what these walks held. `photos` are those that went with them.
    func forget(walksFrom dates: [Date], photos: Set<String> = []) {
        guard !dates.isEmpty else { return lock.withLock { isForgetting = false } }
        lock.withLock {
            isForgetting = false
            forgettings += 1
            removePictures(of: Set(dates.map { LunationCalendar.lunation(containing: $0).index }))
            let before = colors(), left = before.filter { !photos.contains($0.key) }
            if left != before {
                remove(colorsFile)
                attempt { try JSONEncoder().encode(left).write(to: colorsFile, options: .atomic) }
            }
            remove(folder.appending(path: "Shared"))
            remove(films)
            remove(routesFile)
            // One page can show walks of several moons, and without a walk the land above it lies elsewhere.
            remove(pagesFolder)
            home?.forget()
        }
        NotificationCenter.default.post(name: Self.forgot, object: self)
    }

    func forgetEverything() {
        lock.withLock {
            isForgetting = false
            forgettings += 1
            remove(folder)
            home?.forget()
            attempt { try ledgerFile.delete() }
        }
        NotificationCenter.default.post(name: Self.forgot, object: self)
    }

    private func removePictures(of moons: Set<Int>) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            if let moon = name.split(separator: "_").first.flatMap({ Int($0) }), moons.contains(moon) {
                remove(folder.appending(path: name))
            }
        }
    }

    // MARK: - Disk

    @discardableResult
    private func write(_ data: Data, to url: URL, edition: Int, if isWanted: () -> Bool = { true }, before: () -> Void = {}) -> Bool {
        lock.withLock {
            guard edition == forgettings, isWanted() else { return false }
            before()
            return attempt {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            }
        }
    }

    private func remove(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        attempt { try FileManager.default.removeItem(at: url) }
    }

    @discardableResult
    private func attempt(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            return true
        } catch {
            print("[EmakiShelf] \(error)")
            return false
        }
    }
}
