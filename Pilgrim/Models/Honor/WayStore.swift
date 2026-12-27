import Foundation

extension JSONDecoder {

    /// Nil only when there is no file. A file that exists but can't be read
    /// throws, so no caller can mistake it for an empty one.
    func decodeStored<T: Decodable>(_ type: T.Type, at url: URL) throws -> T? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        return try decode(type, from: data)
    }

    /// As `decodeStored`, but a file that reads and doesn't decode counts as
    /// none: it never will, so nothing should wait for it.
    func decodeIfIntact<T: Decodable>(_ type: T.Type, at url: URL) throws -> T? {
        do {
            return try decodeStored(type, at: url)
        } catch is DecodingError {
            return nil
        }
    }

    /// For a caller about to write the file back. A failed read throws: it may
    /// succeed next time, and writing now would replace everything in it. A
    /// file that reads but doesn't decode never will, so it is set aside, kept
    /// but out of the way, rather than blocking every later write.
    func decodeForRewrite<T: Decodable>(_ type: T.Type, at url: URL) throws -> T? {
        do {
            return try decodeStored(type, at: url)
        } catch is DecodingError {
            let name = url.deletingPathExtension().lastPathComponent
            let aside = url.deletingLastPathComponent()
                .appendingPathComponent("\(name)-unreadable-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: url, to: aside)
            print("[JSONDecoder] \(name).json didn't decode; kept as \(aside.lastPathComponent)")
            return nil
        }
    }
}

struct WayLink: Codable, Equatable {
    let wayId: String
    /// The companion's timeline at arrival, recorded by the engine; nil when
    /// the walk ended before the end of the Way.
    let theirSeconds: Double?
    let yourSeconds: Double?
}

/// Application Support/Ways: one folder per Way, an index from walk UUID to
/// Way id, and the sharer's-promise sweep. The whole tree is excluded from
/// iCloud backup so a restore can never resurrect swept voices.
final class WayStore {

    static let shared: WayStore = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return WayStore(baseDirectory: appSupport.appendingPathComponent("Ways", isDirectory: true))
    }()

    private let fileManager = FileManager.default
    private let base: URL
    /// Injectable so tests can advance "now" deterministically instead of
    /// racing `iso8601`'s whole-second precision with real sleeps.
    private let now: () -> Date
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private struct Accepted: Codable { let acceptedAt: Date }

    init(baseDirectory: URL, now: @escaping () -> Date = Date.init) {
        base = baseDirectory
        self.now = now
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        var url = base
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    // MARK: - Ways

    /// Ids are built by code (`share:` + a validated share id, `walk:` + a
    /// UUID, `pilgrimage:` + a validated route slug and stage index). The
    /// store still refuses anything else so a stray folder name or a future
    /// caller can never turn an id into a path outside `Ways/`.
    static func isValidId(_ id: String) -> Bool {
        id.range(of: "\\A(share:[A-Za-z0-9_-]{10}|walk:[0-9A-Fa-f-]{36}|pilgrimage:[a-z0-9-]{1,64}:[0-9]{1,3})\\z",
                 options: .regularExpression) != nil
    }

    /// The dataset's slug rule (spec 2.4). Checked before a route id is used
    /// in any path or URL, the way `WayImporter.isShareId` guards a share id.
    static func isValidRouteId(_ id: String) -> Bool {
        id.range(of: "\\A[a-z0-9-]{1,64}\\z", options: .regularExpression) != nil
    }

    static func stageWayId(routeId: String, stageIndex: Int) -> String {
        "pilgrimage:\(routeId):\(stageIndex)"
    }

    /// The folder every downloaded route's package sits under. The package
    /// manager writes its own swap marker here, beside the routes rather than
    /// inside one, so no route's removal can take it.
    var pilgrimageRoot: URL { base.appendingPathComponent("pilgrimage", isDirectory: true) }

    /// Where a downloaded route's `route.json`, `release.txt`, and ledger
    /// live — beside the stage Ways, never inside one, so Replace and Remove
    /// can take the stages and leave the record of having walked them.
    /// "pilgrimage" is not a valid Way id, so `list()` steps over this folder.
    func pilgrimageDirectory(for routeId: String) -> URL? {
        guard Self.isValidRouteId(routeId) else { return nil }
        return pilgrimageRoot.appendingPathComponent(routeId, isDirectory: true)
    }

    /// Route ids with a package folder on this phone. A folder left holding
    /// only its ledger still appears here; the package manager decides what
    /// counts as installed. Anything that is not a route slug — the swap
    /// marker included — is stepped over.
    func pilgrimageRouteIds() -> [String] {
        ((try? fileManager.contentsOfDirectory(atPath: pilgrimageRoot.path)) ?? []).filter(Self.isValidRouteId)
    }

    func save(_ way: Way) throws {
        guard Self.isValidId(way.id) else { throw CocoaError(.fileWriteInvalidFileName) }
        let dir = directory(for: way.id)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        if case .ownWalk = way.source { try fileRepliesByRecording(id: way.id) }
        try encoder.encode(way).write(to: wayURL(for: way.id), options: .atomic)
        let accepted = dir.appendingPathComponent("accepted.json")
        if !fileManager.fileExists(atPath: accepted.path) {
            try encoder.encode(Accepted(acceptedAt: now())).write(to: accepted, options: .atomic)
        }
    }

    func load(id: String) -> Way? {
        guard Self.isValidId(id) else { return nil }
        return try? decoder.decodeStored(Way.self, at: wayURL(for: id))
    }

    func acceptedAt(id: String) -> Date? {
        guard Self.isValidId(id) else { return nil }
        guard let data = try? Data(contentsOf: directory(for: id).appendingPathComponent("accepted.json")),
              let accepted = try? decoder.decode(Accepted.self, from: data) else { return nil }
        return accepted.acceptedAt
    }

    func list() -> [Way] {
        let ids = (try? fileManager.contentsOfDirectory(atPath: base.path)) ?? []
        return ids.filter(Self.isValidId).compactMap { load(id: $0) }
            .sorted { (acceptedAt(id: $0.id) ?? .distantPast) > (acceptedAt(id: $1.id) ?? .distantPast) }
    }

    func delete(id: String) {
        guard Self.isValidId(id) else { return }
        try? fileManager.removeItem(at: directory(for: id))
        for file in (try? linkFiles()) ?? [] where (try? link(in: file))?.wayId == id {
            try? fileManager.removeItem(at: file)
        }
        guard let index = try? loadIndex(), index.values.contains(where: { $0.wayId == id }) else { return }
        try? encoder.encode(index.filter { $0.value.wayId != id }).write(to: indexURL, options: .atomic)
    }

    // MARK: - Media

    /// No `isValidId` guard here: only callers that already hold a Way id
    /// loaded from disk or a stored `WayLink` reach these, so `directory(for:)`'s
    /// precondition is the correct last line of defense against a bad id.
    func mediaDirectory(for id: String) -> URL {
        directory(for: id).appendingPathComponent("media", isDirectory: true)
    }

    func mediaURL(for id: String, relative: String) -> URL {
        mediaDirectory(for: id).appendingPathComponent(relative)
    }

    func hasMedia(id: String) -> Bool {
        guard Self.isValidId(id) else { return false }
        let contents = (try? fileManager.contentsOfDirectory(atPath: mediaDirectory(for: id).path)) ?? []
        return !contents.isEmpty
    }

    func deleteMedia(id: String) {
        guard Self.isValidId(id) else { return }
        try? fileManager.removeItem(at: mediaDirectory(for: id))
    }

    func diskUsage(id: String) -> Int {
        guard Self.isValidId(id) else { return 0 }
        return fileManager.sizeOfDirectory(at: directory(for: id)) ?? 0
    }

    func diskUsage(of ways: [Way]) -> Int {
        ways.reduce(0) { $0 + diskUsage(id: $1.id) }
    }

    // MARK: - Replies and the walk index

    /// Each reply is filed under what it answers. For an own walk's voice that
    /// is its recording: the voices are numbered by the recordings still on the
    /// phone, so deleting one renumbers every voice after it. Any other Way
    /// keeps its numbers for good, and there the number is the key.
    ///
    /// Up to 2.2.0 an own walk's replies were filed by number too. Those mean
    /// the numbers of the Way saved beside them, so they are read through it,
    /// and filed by recording before `save` replaces it.
    func setReply(wayId: String, originN: Int, relativePath: String, originPath: String? = nil) throws {
        guard Self.isValidId(wayId) else { throw CocoaError(.fileWriteInvalidFileName) }
        var stored = try repliesForRewrite(id: wayId)
        stored[originPath ?? String(originN)] = relativePath
        // An own walk's Way is first saved when the walk ends, after its replies.
        try fileManager.createDirectory(at: directory(for: wayId), withIntermediateDirectories: true)
        try saveReplies(stored, for: wayId)
    }

    /// The replies filed by number: every one, on a Way that isn't an own walk.
    func replies(for id: String) -> [Int: String] {
        Self.numbered(storedReplies(id: id))
    }

    /// The replies under the numbers `way` gives its voices.
    func replies(for way: Way) -> [Int: String] {
        let stored = storedReplies(id: way.id)
        guard case .ownWalk = way.source, !stored.isEmpty else { return Self.numbered(stored) }
        let filed = filedByRecording(stored, saved: load(id: way.id))
        return Self.recordings(of: way).reduce(into: [:]) { replies, voice in
            replies[voice.key] = filed[voice.value] ?? filed[String(voice.key)]
        }
    }

    private func filedByRecording(_ stored: [String: String], saved: Way?) -> [String: String] {
        guard stored.keys.contains(where: { Int($0) != nil }), let saved else { return stored }
        let recordings = Self.recordings(of: saved)
        var filed = stored
        for (key, reply) in stored {
            guard let recording = Int(key).flatMap({ recordings[$0] }) else { continue }
            filed[key] = nil
            // A reply already filed by recording is the later one.
            if stored[recording] == nil { filed[recording] = reply }
        }
        return filed
    }

    /// Before an own walk's Way is replaced by one whose numbers may differ.
    /// Throws rather than let the only record of the old numbers go first.
    private func fileRepliesByRecording(id: String) throws {
        guard let saved = try decoder.decodeIfIntact(Way.self, at: wayURL(for: id)) else { return }
        let stored = try repliesForRewrite(id: id)
        let filed = filedByRecording(stored, saved: saved)
        if filed != stored { try saveReplies(filed, for: id) }
    }

    private func storedReplies(id: String) -> [String: String] {
        guard Self.isValidId(id) else { return [:] }
        return (try? decoder.decodeStored([String: String].self, at: repliesURL(for: id))) ?? [:]
    }

    private func repliesForRewrite(id: String) throws -> [String: String] {
        try decoder.decodeForRewrite([String: String].self, at: repliesURL(for: id)) ?? [:]
    }

    private func saveReplies(_ stored: [String: String], for id: String) throws {
        try encoder.encode(stored).write(to: repliesURL(for: id), options: .atomic)
    }

    private func wayURL(for id: String) -> URL {
        directory(for: id).appendingPathComponent("way.json")
    }

    private func repliesURL(for id: String) -> URL {
        directory(for: id).appendingPathComponent("replies.json")
    }

    private static func numbered(_ stored: [String: String]) -> [Int: String] {
        Dictionary(stored.compactMap { key, value in Int(key).map { ($0, value) } }, uniquingKeysWith: { first, _ in first })
    }

    /// The recording behind each voice, by the voice's number.
    private static func recordings(of way: Way) -> [Int: String] {
        way.moments.reduce(into: [:]) { recordings, moment in
            guard let number = moment.voiceNumber else { return }
            recordings[number] = moment.recordingPath
        }
    }

    func link(walkUUID: UUID, to wayId: String, arrival: (theirSeconds: Double, yourSeconds: Double)?) throws {
        guard Self.isValidId(wayId) else { throw CocoaError(.fileWriteInvalidFileName) }
        let link = WayLink(wayId: wayId, theirSeconds: arrival?.theirSeconds, yourSeconds: arrival?.yourSeconds)
        try fileManager.createDirectory(at: linksDirectory, withIntermediateDirectories: true)
        try encoder.encode(link).write(to: linkFile(forWalk: walkUUID), options: .atomic)
    }

    func wayLink(forWalk uuid: UUID) -> WayLink? {
        (try? link(in: linkFile(forWalk: uuid))) ?? (try? loadIndex())?[uuid.uuidString]
    }

    func wayId(forWalk uuid: UUID) -> String? { wayLink(forWalk: uuid)?.wayId }

    func way(forWalk uuid: UUID) -> Way? { wayId(forWalk: uuid).flatMap(load(id:)) }

    /// Nil when a link can't be read, and nobody can say what was walked.
    private var walkedIds: Set<String>? {
        guard let index = try? loadIndex(),
              let links = try? linkFiles().map({ try link(in: $0) }) else { return nil }
        return Set(index.values.map(\.wayId) + links.compactMap { $0?.wayId })
    }

    // MARK: - Sweep

    /// Share Ways past their expiry: unwalked → whole folder; walked → media
    /// only. Own-walk Ways never expire. Returns the ids touched.
    ///
    /// A walk that crashed counts as walked: its Way has no link until
    /// recovery writes one, and the launch sweep can run first. The checkpoint
    /// is read before the index because recovery links and only then deletes
    /// it, so one of the two always names the Way.
    @discardableResult
    func sweepExpired(now: Date, crashedWalkWay: () -> String? = WalkSessionGuard.checkpointWayId) -> [String] {
        let expired = list().filter { way in way.expires.map { $0 <= now } ?? false }.map(\.id)
        guard !expired.isEmpty else { return [] }
        let crashed = crashedWalkWay()
        let walked = walkedIds
        for id in expired {
            retire(id: id, walked: id == crashed ? nil : walked)
        }
        return expired
    }

    /// The sweep's rule, applied to Ways a route no longer carries. A walk in
    /// the journal still names its stage, so a walked Way keeps `way.json`,
    /// its replies, and its index link and loses only its media; an unwalked
    /// one goes whole. Batched because `delete(id:)` reads every link on
    /// every call and a two-hundred-stage route would pay that two hundred
    /// times — here the index is read once and, since retiring never drops a
    /// link, written not at all.
    func retireMany(ids: [String]) {
        let walked = walkedIds
        for id in ids { retire(id: id, walked: walked) }
    }

    // MARK: - Private

    /// `walked` is nil when it isn't known, and then the Way stays: a walk may
    /// still name it. Its media goes either way, as the sharer was promised.
    private func retire(id: String, walked: Set<String>?) {
        guard Self.isValidId(id) else { return }
        if walked?.contains(id) ?? true {
            deleteMedia(id: id)
        } else {
            // An id no link names is absent from the index by definition, so
            // the folder is the whole of it.
            try? fileManager.removeItem(at: directory(for: id))
        }
    }

    private func directory(for id: String) -> URL {
        precondition(Self.isValidId(id), "WayStore: invalid way id \(id)")
        return base.appendingPathComponent(id, isDirectory: true)
    }

    /// One file per walk, as on Android, so writing one walk's link can never
    /// cost another its own. "links" is not a valid Way id, so `list()` steps
    /// over this folder.
    private var linksDirectory: URL { base.appendingPathComponent("links", isDirectory: true) }

    private func linkFile(forWalk uuid: UUID) -> URL {
        linksDirectory.appendingPathComponent("\(uuid.uuidString).json")
    }

    private func linkFiles() throws -> [URL] {
        guard fileManager.fileExists(atPath: linksDirectory.path) else { return [] }
        return try fileManager.contentsOfDirectory(at: linksDirectory, includingPropertiesForKeys: nil)
            .filter { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil }
    }

    private func link(in file: URL) throws -> WayLink? {
        try decoder.decodeIfIntact(WayLink.self, at: file)
    }

    /// Every link written up to 2.2.0. Only ever read, or shortened by `delete`.
    private var indexURL: URL { base.appendingPathComponent("index.json") }

    private func loadIndex() throws -> [String: WayLink] {
        try decoder.decodeIfIntact([String: WayLink].self, at: indexURL) ?? [:]
    }
}
