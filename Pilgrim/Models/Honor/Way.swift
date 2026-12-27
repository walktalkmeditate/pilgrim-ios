import Foundation

struct WayCoordinate: Codable, Equatable {
    let lat: Double
    let lon: Double
}

struct WayPoint: Codable, Equatable {
    let lat: Double
    let lon: Double
    let alt: Double?
    /// Seconds since departure. Wall clock: the original walker's pauses
    /// are inside it, so the companion rests where they rested.
    let t: Double
}

enum VoiceKind: String, Codable { case spoken, ambient }

enum WayMedia: Codable, Equatable {
    /// Relative to `Ways/{id}/media/`.
    case file(String)
    /// Own walk: relative to the Documents directory.
    case recording(relativePath: String)
    /// Own walk: PhotoKit asset.
    case photoAsset(localIdentifier: String)
}

enum WayMomentKind: Codable, Equatable {
    case voice(endFrac: Double, duration: Double, kind: VoiceKind, media: WayMedia)
    case photo(media: WayMedia)
    case waypoint(label: String, icon: String)
    case rest(minutes: Int)
    case meditation(minutes: Int, isEstimate: Bool)
}

struct WayMoment: Codable, Equatable, Identifiable {
    let id: String
    /// Distance fraction along the route: orders moments and gates progress.
    let frac: Double
    /// The true place when the source knows it. Triggers fire on this;
    /// nil falls back to `WayGeometry.coordinate(atFrac:)`.
    let at: WayCoordinate?
    let kind: WayMomentKind
    /// The street or place the sharer's page names for a voice, when the
    /// worker had one. Optional and last: older `way.json` files lack it.
    var place: String?
    /// What they said, when the source transcribed it: the walker's own
    /// recordings carry one; shared walks carry the worker's. Optional and
    /// last, like `place`.
    var transcript: String?
    /// The dataset's description of this place, or a line composed from its
    /// structured fields. Optional and last, like `place`.
    var text: String?
    /// Localized names by language code; the card shows one, in the language
    /// of the place.
    var names: [String: String]?
    /// When the place invites sitting, how long the dataset suggests.
    var sitMinutes: Int?
    /// The waypoint's own coordinate, for the map pin. `at` is its projection
    /// onto the line, so the 60 m trigger fires as the walker passes on the
    /// trail even when the place itself stands well off it.
    var pin: WayCoordinate?

    /// The first sentence of the transcript, for a card that has one line
    /// to spare. Nil when there is nothing to quote.
    var transcriptLine: String? { WayMoment.firstSentence(of: transcript, maxCharacters: 120) }

    static let maxTranscriptCharacters = 600

    /// Trims, drops the empty, and caps at `maxTranscriptCharacters`.
    static func trimmedTranscript(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxTranscriptCharacters))
    }

    static func firstSentence(of transcript: String?, maxCharacters: Int) -> String? {
        guard let transcript = trimmedTranscript(transcript) else { return nil }
        var sentence = transcript
        if let end = transcript.firstIndex(where: { ".!?".contains($0) }) {
            sentence = String(transcript[...end])
        }
        if sentence.count > maxCharacters {
            let cut = sentence.prefix(maxCharacters)
            let atWord = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)
            return atWord + "…"
        }
        return sentence
    }

    var isVoice: Bool {
        if case .voice = kind { return true }
        return false
    }

    /// The `n` of a `voice-n` id, which is what a reply is filed under. Nil
    /// for every other kind of moment.
    var voiceNumber: Int? {
        id.hasPrefix("voice-") ? Int(id.dropFirst("voice-".count)) : nil
    }

    /// The walker's own recording behind a voice, which stays the same when the
    /// voice's number doesn't. Nil for a shared walk's downloaded voice.
    var recordingPath: String? {
        guard case .voice(_, _, _, .recording(let path)) = kind else { return nil }
        return path
    }

    /// The fudasho's number when this place is one of the numbered stamp
    /// temples, nil otherwise — both the test for "is this a temple" and the
    /// source of the word the caption uses, so the notice can never name a
    /// temple the rule did not recognise.
    ///
    /// Read from `text`, which the dataset writes as "Temple 10 · …", and
    /// deliberately not from `icon == "seal"`: a seal means a stamp is
    /// available, which is equally true of Camino pilgrim offices, Spanish
    /// cathedrals and Kumano shrines — 48 such places across the routes that
    /// ship today — while only the numbered temples keep an office that
    /// shuts. Only the digits are taken, so a change to the separator can
    /// never put half a sentence on a caption line, and the temples are
    /// numbered from one, so a zero is a typo and names nothing.
    var templeNumber: Int? {
        guard let text, text.hasPrefix(Self.templePrefix) else { return nil }
        let digits = text.dropFirst(Self.templePrefix.count).prefix { $0.isASCII && $0.isNumber }
        guard (1...4).contains(digits.count), let number = Int(digits), number > 0 else { return nil }
        return number
    }

    private static let templePrefix = "Temple "

    /// The file behind a voice or photo moment; nil for the other kinds.
    var media: WayMedia? {
        switch kind {
        case .voice(_, _, _, let media): return media
        case .photo(let media): return media
        case .waypoint, .rest, .meditation: return nil
        }
    }
}

/// A service point on the stage: drawn on the map, never a moment, never
/// tappable. The six kinds the dataset carries.
enum WayMarkKind: String, Codable, Equatable {
    case water, food, bed, transport, supply, medical
}

struct WayMark: Codable, Equatable, Identifiable {
    let id: String
    let kind: WayMarkKind
    let name: String
    let at: WayCoordinate
    /// Projection onto the stage slice: what the water watcher compares the
    /// walker's progress against.
    let frac: Double
    /// Distance from the line. A fountain 250 m off the trail is a detour,
    /// not a drink, so the watcher ignores it.
    let offLineMeters: Double
}

struct WayStageHours: Codable, Equatable {
    let min: Double
    let max: Double
}

/// When a route's stamp office opens and shuts, in minutes since midnight.
/// On the Shikoku henro the nōkyōjo closes at 17:00 while the temple grounds
/// stay open: a walker who arrives between the two gets no stamp and walks
/// back for one another day.
///
/// Minutes rather than the dataset's "17:00" because the parse belongs at the
/// import boundary, with every other number the package carries — the rule
/// that reads this on every fix is then arithmetic and can never meet a
/// malformed hour.
struct WayStampHours: Codable, Equatable {
    let opensMinutes: Int
    let closesMinutes: Int
}

struct WayStagePlace: Codable, Equatable {
    let name: String
    let at: WayCoordinate
}

/// The stage block a pilgrimage Way carries: what the morning card reads at
/// Begin, what the arrival reflection closes with, and the identity the
/// ledger checks a stage against after an update.
struct WayStage: Codable, Equatable {
    let routeId: String
    /// Zero-based, as the dataset numbers stages.
    let index: Int
    let count: Int
    let name: String
    let theme: String
    let narrative: String
    let closing: String
    let warnings: [String]
    let distanceKm: Double
    let gainMeters: Double
    let hours: WayStageHours
    let difficulty: String
    let start: WayStagePlace
    let end: WayStagePlace
}

enum WaySource: Codable, Equatable {
    case ownWalk(UUID)
    case share(id: String, pageURL: URL)
    /// One stage of a downloaded pilgrimage route. No page, no expiry: a
    /// route never returns to the trail on its own.
    case pilgrimage(routeId: String, stageIndex: Int)

    /// `PilgrimagePackageManager` writes and rewrites this Way's `way.json`
    /// as packages install and update. Nothing else may save over it: a copy
    /// captured before an Update redrew the stage would be written back on
    /// top of the redrawn one.
    var isPackageOwned: Bool {
        if case .pilgrimage = self { return true }
        return false
    }
}

struct WayWeather: Codable, Equatable {
    let condition: String
    let temperatureC: Double?
}

enum WaySpanKind: String, Codable {
    case meditating, talking
}

/// A stretch of the Way walked in a practice other than walking, by distance
/// fraction. The ghost line colors these the way the walk's own route does.
struct WaySpan: Codable, Equatable {
    let startFrac: Double
    let endFrac: Double
    let kind: WaySpanKind
}

struct Way: Codable, Equatable {
    let id: String
    let source: WaySource
    let title: String
    let departedAt: Date
    let tzIdentifier: String?
    let expires: Date?
    let route: [WayPoint]
    let totalDistanceMeters: Double
    let theirActiveSeconds: Double
    let moments: [WayMoment]
    let weather: WayWeather?
    /// Optional and last so a `way.json` written before spans existed still
    /// decodes (as an all-walking Way) and every call site keeps its shape.
    var spans: [WaySpan]?
    /// Service points, drawn and never triggered. Optional and last, like
    /// `spans`, so a `way.json` written before stages still decodes.
    var marks: [WayMark]?
    /// Present only for a pilgrimage stage.
    var stage: WayStage?
    /// The route's stamp hours, copied onto each of its stages at import so
    /// the walk reads one Way and nothing else. Optional and last, like
    /// `spans` and `marks`: a `way.json` written before stamp hours existed
    /// still decodes, and every route that declares no hours stays silent.
    var stampHours: WayStampHours?

    var voiceCount: Int { moments.filter(\.isVoice).count }
    var photoCount: Int {
        moments.filter { if case .photo = $0.kind { return true } else { return false } }.count
    }

    /// A Way that came from a downloaded route. Honor speaks differently
    /// about one: no other walker, so no companion, no soft tap, no date.
    var isPilgrimageStage: Bool { stage != nil }

    var kind: HonorWayKind {
        if isPilgrimageStage { return .stage }
        if case .ownWalk = source { return .own }
        return .shared
    }

    /// Only a share's voices leave: a walker's own stay in their recordings.
    func hasReturnedToTrail(at now: Date) -> Bool {
        guard voiceCount + photoCount > 0, let expires else { return false }
        return expires <= now
    }
}

/// `id` is already the store's folder name, so `.sheet(item:)` can key the
/// overview off the Way itself.
extension Way: Identifiable {}
