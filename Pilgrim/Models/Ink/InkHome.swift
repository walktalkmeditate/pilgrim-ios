import CoreGraphics
import Foundation

/// Path on the home screen. The app paints the land without the moon and the walker, and the widget puts both on it by the hour,
/// so that it is right for weeks without the app. This file belongs to both, and knows nothing of the brush.
///
/// Every measure is on a picture 1000 wide, downward from its top.
enum InkHomeSize: String, CaseIterable, Codable, Sendable {
    /// `page` takes most of a home screen, from iOS 27 on.
    case small, medium, large, page

    /// Those that this phone can show.
    static let here: [InkHomeSize] = { if #available(iOS 27.0, *) { allCases } else { [.small, .medium, .large] } }()

    var tall: Double {
        switch self {
        case .small: 1000
        case .medium: 467
        case .large: 1047
        case .page: 1647
        }
    }

    /// The width of the picture that is kept. The system refuses a widget with larger ones.
    var pixels: Int {
        switch self {
        case .small: 560
        case .medium: 1000
        case .large: 820
        case .page: 660
        }
    }

    var horizon: Double {
        switch self {
        case .small: 500
        case .medium: 215
        case .large: 480
        case .page: 760
        }
    }

    /// How high the hills are, where 1 is as high as on Path.
    var hills: Double {
        switch self {
        case .small: 0.9
        case .medium: 0.44
        case .large: 0.85
        case .page: 1.25
        }
    }

    /// How large the walker is when they are close.
    var figure: Double {
        switch self {
        case .small: 330
        case .medium: 165
        case .large: 235
        case .page: 330
        }
    }

    var moon: (x: Double, y: Double, radius: Double) {
        switch self {
        case .small: (742, 224, 74)
        case .medium: (742, 99, 74)
        case .large: (742, 204, 74)
        case .page: (742, 330, 92)
        }
    }

    var lake: (x: Double, y: Double, width: Double, tilt: Double) {
        switch self {
        case .small: (690, 700, 440, 0.26)
        case .medium: (700, 318, 380, 0.17)
        case .large: (710, 700, 400, 0.3)
        case .page: (690, 1040, 480, 0.34)
        }
    }

    /// Half as wide as the trail is where it leaves the picture.
    var trailWidth: Double {
        switch self {
        case .small: 26
        case .medium: 15
        case .large: 20
        case .page: 28
        }
    }

    /// The trail from where it comes into sight, at 0, to the lower edge, at 1.
    func trail(_ part: Double) -> (x: Double, y: Double) {
        let (from, to, bend): ((Double, Double), (Double, Double), Double) = switch self {
        case .small: ((430, 585), (330, 1060), 70)
        case .medium: ((380, 262), (170, 508), 70)
        case .large: ((470, 575), (420, 1130), 90)
        case .page: ((470, 885), (380, 1740), 130)
        }
        return (from.0 + (to.0 - from.0) * part + sin(pow(part, 0.6) * 5.6) * bend * part, from.1 + (to.1 - from.1) * part)
    }

    /// Where the walker's feet are on the trail, and how large they are there.
    func walker(at part: Double) -> (x: Double, y: Double, height: Double) {
        let place = trail(part)
        return (place.x, place.y, figure * (0.22 + 0.78 * pow(part, 0.8)))
    }

    /// Where they sit after dark.
    var seat: (x: Double, y: Double, height: Double) { (lake.x - lake.width * 0.62, lake.y + lake.width * lake.tilt * 0.55, figure * 0.72) }
    /// Where the lantern for another year floats: its waterline.
    var lantern: (x: Double, y: Double) { (lake.x - lake.width * 0.06, lake.y + lake.width * lake.tilt * 0.06) }
}

/// The land is painted in these lights. From one to the next the widget goes over by itself.
enum InkHomeLight: String, CaseIterable, Codable, Sendable {
    case night, late, dusk, low, day, noon

    /// How high the sun stands in it.
    var sun: Double {
        switch self {
        case .night: -22
        case .late: -9
        case .dusk: -3
        case .low: 5
        case .day: 14
        case .noon: 40
        }
    }

    /// The closest of those that are painted already.
    static func closest(to sun: Double, of painted: Set<InkHomeLight> = Set(allCases)) -> InkHomeLight? {
        let sun = min(40, max(-22, sun))
        return allCases.filter(painted.contains).min { abs($0.sun - sun) < abs($1.sun - sun) }
    }
}

/// What the app leaves for the widget besides pictures. All of it stays on the phone.
struct InkHomeNote: Codable, Equatable, Sendable {
    var isOn = false
    /// Which paper by day and which with the phone in the dark. The same twice when a theme is chosen.
    var paper = "light", darkPaper = "dark"
    /// Rounded to a degree: enough for sunrise, and no more.
    var latitude, longitude: Double?
    var isSouthern = false
    /// Which pictures belong together. Another land has another.
    var land = ""
    /// Whether there is a lake to touch.
    var hasWater = false
    /// Where the moon lies on that lake on the nights when it is full, by size: across, down and how large. Only a round walk has room for it.
    var mirrors: [String: [Double]] = [:]
    /// When the walk began that is on now.
    var walkingSince: Date?
    /// Somebody has looked at how to add the widget, so every size is painted before it is there.
    var isAsked = false
    /// Walks of other years by the day they were on, such as "12-27".
    var lanterns: [String: UUID] = [:]
}

extension InkHomeNote {
    /// After an update the widget is drawn before the app has been open, with the note of the version before. What that one did not
    /// know yet is as if nobody had said anything, and the rest still counts.
    init(from decoder: Decoder) throws {
        let kept = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys) -> Value? { (try? kept.decodeIfPresent(Value.self, forKey: key)) ?? nil }
        self.init()
        isOn = read(.isOn) ?? isOn
        paper = read(.paper) ?? paper
        darkPaper = read(.darkPaper) ?? darkPaper
        latitude = read(.latitude)
        longitude = read(.longitude)
        isSouthern = read(.isSouthern) ?? isSouthern
        land = read(.land) ?? land
        hasWater = read(.hasWater) ?? hasWater
        mirrors = read(.mirrors) ?? mirrors
        walkingSince = read(.walkingSince)
        isAsked = read(.isAsked) ?? isAsked
        lanterns = read(.lanterns) ?? lanterns
    }
}

/// What a widget of one size shows: their own land, or the one that comes with the app, so that there is always one.
struct InkHomeShown {
    let shelf: InkHomeShelf
    let note: InkHomeNote

    init(_ size: InkHomeSize, _ note: InkHomeNote, own: InkHomeShelf = .standard, plain: InkHomeShelf = .plain) {
        if own.isReady(note, size) {
            (shelf, self.note) = (own, note)
            return
        }
        var land = plain.note
        (land.latitude, land.longitude, land.isSouthern, land.walkingSince) = (note.latitude, note.longitude, note.isSouthern, note.walkingSince)
        // A theme chosen in the app counts while their own land is on its way. It comes in two papers only.
        if note.isOn { (land.paper, land.darkPaper) = (note.paper == "light" ? "light" : "dark", note.darkPaper == "light" ? "light" : "dark") }
        (shelf, self.note) = (plain, land)
    }
}

/// The picture for one hour.
struct InkHomeMoment: Equatable, Sendable {
    enum Walker: Equatable, Sendable { case walking(Double), sitting, away }

    var sun: Double
    /// How much of the moon is lit, and on which side.
    var lit: Double
    var isRightSide: Bool
    var walker: Walker
    var lantern: UUID?
    /// A few nights of each month the moon is on the water, too.
    var isMoonOnWater: Bool { sun < -6 && lit > 0.9 }

    /// They come down the trail as the day passes, and after dark they sit by the water. During a walk they are with their person.
    init(at date: Date, _ note: InkHomeNote, zone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date), phase = LunarPhase.current(date: date)
        let hour = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
        sun = Self.sun(at: date, hour: hour, note, zone: zone)
        lit = phase.illumination
        isRightSide = phase.isWaxing != note.isSouthern
        lantern = note.lanterns[Self.day(parts.month ?? 0, parts.day ?? 0)]
        if let since = note.walkingSince, (-60..<86400).contains(date.timeIntervalSince(since)) {
            walker = .away
        } else {
            walker = sun < -4 ? .sitting : .walking(0.1 + 0.7 * min(1, max(0, (hour - 6) / 14)))
        }
    }

    static func day(_ month: Int, _ day: Int) -> String { String(format: "%02d-%02d", month, day) }

    /// After a journey the last walk may be on the other side of the world, and then the hour is the phone's.
    private static func sun(at date: Date, hour: Double, _ note: InkHomeNote, zone: TimeZone) -> Double {
        guard let latitude = note.latitude, let longitude = note.longitude else { return 45 * sin((hour - 6) / 12 * .pi) }
        let clock = (Double(zone.secondsFromGMT(for: date)) - zone.daylightSavingTimeOffset(for: date)) / 240
        let apart = abs((longitude - clock + 540).truncatingRemainder(dividingBy: 360) - 180)
        return SolarHorizon.solarAltitude(date: date, latitude: latitude, longitude: apart > 40 ? clock : longitude)
    }
}

/// Where the app leaves the pictures and the widget finds them. They hold the shapes of routes, so they are removed with a walk.
final class InkHomeShelf: @unchecked Sendable {
    static let group = "group.org.walktalkmeditate.pilgrim"
    static let standard = InkHomeShelf(folder: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "Ink"))
    /// The land that comes with the app: `PilgrimWidget/Plain`, which only the widget carries.
    static let plain = InkHomeShelf(folder: Bundle.main.resourceURL, isFlat: true)

    enum Figure: String, CaseIterable { case standing, sitting, lantern }

    /// Nil when the phone has no such folder. Then there is nothing to read, and the widget is as it was before Ink.
    let folder: URL?
    /// A bundle has all of its files in one place.
    private let isFlat: Bool
    init(folder: URL?, isFlat: Bool = false) { (self.folder, self.isFlat) = (folder, isFlat) }

    private func url(_ name: String, in group: String) -> URL? { folder?.appending(path: isFlat ? name : "\(group)/\(name)") }

    // MARK: - Pictures

    func picture(_ size: InkHomeSize, _ paper: String, _ light: InkHomeLight, land: String) -> URL? {
        url("\(land)_\(size.rawValue)_\(paper)_\(light.rawValue).jpg", in: "Land")
    }

    func figure(_ figure: Figure, _ paper: String, isNight: Bool) -> URL? {
        url("\(figure.rawValue)_\(paper)_\(isNight ? "night" : "day").png", in: "Figures")
    }

    var moon: URL? { url("moon.png", in: "Figures") }
    /// The moon as it lies on water.
    var mirror: URL? { url("mirror.png", in: "Figures") }

    // MARK: - The scroll of a walk

    /// The walker's pictures on the scroll.
    enum Pose: Hashable, Sendable {
        case standing, step(Int), sitting, greeting

        static let all: [Pose] = [.standing] + (0..<8).map { .step($0) } + [.sitting, .greeting]
        var name: String { if case .step(let number) = self { "step\(number)" } else { "\(self)" } }
    }

    func pose(_ pose: Pose, _ paper: String, isNight: Bool) -> URL? { url("walk-\(pose.name)_\(paper)_\(isNight ? "night" : "day").png", in: "Figures") }
    func visitor(_ visitor: InkTile.Visitor, isNight: Bool) -> URL? { url("\(visitor.rawValue)_\(isNight ? "night" : "day").png", in: "Figures") }

    func scene(_ kind: InkTile.Kind, isMisty: Bool, _ paper: String, _ light: InkHomeLight, of walk: Int) -> URL? {
        url("\(walk)_\(kind.rawValue)\(isMisty ? "-mist" : "")_\(paper)_\(light.rawValue).jpg", in: "Walk")
    }

    /// The scene in this light, or in the closest one that is painted.
    func scene(_ kind: InkTile.Kind, isMisty: Bool, _ paper: String, closestTo light: InkHomeLight, of walk: Int) -> URL? {
        self.light(of: kind, isMisty: isMisty, paper, closestTo: light, of: walk).flatMap { scene(kind, isMisty: isMisty, paper, $0, of: walk) }
    }

    func light(of kind: InkTile.Kind, isMisty: Bool = false, _ paper: String, closestTo light: InkHomeLight, of walk: Int) -> InkHomeLight? {
        let painted = InkHomeLight.allCases.filter { scene(kind, isMisty: isMisty, paper, $0, of: walk).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
        return InkHomeLight.closest(to: light.sun, of: Set(painted))
    }

    /// Only the pictures of these walks stay.
    func tidyScenes(keeping walks: Set<Int>) {
        guard let place = folder?.appending(path: "Walk"), let names = try? FileManager.default.contentsOfDirectory(atPath: place.path) else { return }
        for name in names where !walks.contains(where: { name.hasPrefix("\($0)_") }) { remove(place.appending(path: name)) }
    }

    func lights(_ size: InkHomeSize, _ paper: String, land: String) -> Set<InkHomeLight> {
        Set(InkHomeLight.allCases.filter { picture(size, paper, $0, land: land).map { FileManager.default.fileExists(atPath: $0.path) } ?? false })
    }

    func isReady(_ note: InkHomeNote, _ size: InkHomeSize) -> Bool {
        note.isOn && !note.land.isEmpty && [note.paper, note.darkPaper].allSatisfy { !lights(size, $0, land: note.land).isEmpty }
    }

    func keep(_ data: Data, at url: URL?) throws {
        guard let url, var folder else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Other than the app's caches, a shared folder would go into the phone's backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try data.write(to: url, options: .atomic)
    }

    /// Pictures of a land that is no longer this one.
    func tidy(keeping land: String) {
        for name in names where !name.hasPrefix(land + "_") { remove(folder?.appending(path: "Land/\(name)")) }
    }

    /// Whatever shows a route.
    func forget() {
        remove(folder?.appending(path: "Land"))
        wished = nil
        var note = note
        (note.land, note.hasWater, note.mirrors, note.lanterns, note.latitude, note.longitude) = ("", false, [:], [:], nil, nil)
        self.note = note
    }

    var names: [String] { folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.appending(path: "Land").path) } ?? [] }

    private func remove(_ url: URL?) {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
        do { try FileManager.default.removeItem(at: url) } catch { print("[InkHomeShelf] \(error)") }
    }

    // MARK: - The note, and rings on the water

    var note: InkHomeNote {
        get {
            guard let data = folder.flatMap({ try? Data(contentsOf: $0.appending(path: "note.json")) }) else { return InkHomeNote() }
            return (try? JSONDecoder().decode(InkHomeNote.self, from: data)) ?? InkHomeNote()
        }
        set {
            do { try keep(JSONEncoder().encode(newValue), at: folder?.appending(path: "note.json")) } catch { print("[InkHomeShelf] \(error)") }
        }
    }

    /// How long a widget waits before it asks a locked phone again. A night of asking more often would use up what the system allows for the day.
    static let patience: TimeInterval = 1800

    /// There is a note, but nobody may read it before the phone has been unlocked once after a start.
    var isLocked: Bool {
        guard let url = folder?.appending(path: "note.json"), FileManager.default.fileExists(atPath: url.path) else { return false }
        return (try? Data(contentsOf: url)) == nil
    }

    /// The walk whose lantern was touched. Whoever opens it takes it away.
    var wished: UUID? {
        get { folder.flatMap { try? String(contentsOf: $0.appending(path: "wished"), encoding: .utf8) }.flatMap { UUID(uuidString: $0) } }
        set {
            if let newValue { try? keep(Data(newValue.uuidString.utf8), at: folder?.appending(path: "wished")) } else { remove(folder?.appending(path: "wished")) }
        }
    }

    /// They go up with each touch of the water.
    var rings: Int {
        get { count("rings") }
        set { keep(newValue, as: "rings") }
    }

    private func count(_ name: String) -> Int { folder.flatMap { try? String(contentsOf: $0.appending(path: name), encoding: .utf8) }.flatMap(Int.init) ?? 0 }
    private func keep(_ count: Int, as name: String) { try? keep(Data(String(count).utf8), at: folder?.appending(path: name)) }
}

extension Notification.Name {
    static let pilgrimOpenHome = Notification.Name("pilgrimOpenHome")
}

/// Where a touch on the widget leads, but for the lantern, which leaves its walk on the shelf.
enum InkHomeLink {
    static let path = URL(string: "pilgrim-home://path")!
    static func isPath(_ url: URL) -> Bool { url.scheme == path.scheme }
    static func walk(_ walk: UUID) -> URL { URL(string: "pilgrim-home://walk/\(walk.uuidString)") ?? path }
    static func walk(in url: URL) -> UUID? { isPath(url) && url.host() == "walk" ? UUID(uuidString: url.lastPathComponent) : nil }
}
