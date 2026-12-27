import CoreLocation
import Foundation

/// Pure moment bookkeeping for an honor walk: which moments have been
/// reached, which voice is playing or waiting, and when a waiting voice is
/// abandoned. No Combine, no timers; the engine feeds it fixes and gates.
struct HonorMomentTracker {

    enum Action: Equatable {
        case reached(WayMoment)
        case voiceStart(WayMoment)
        case voicePause
        case voiceResume
        case voiceDropped(WayMoment)
        /// A water source `meters` ahead on the line.
        case markAhead(WayMark, meters: Double)
        /// A stamp temple `meters` ahead, with the office soon to shut.
        case stampAhead(WayMoment, meters: Double)
    }

    /// When the route's stamp office shuts and the clock to read that
    /// against. Absent on every route but Shikoku's, and the notice says
    /// nothing at all without it.
    struct StampOffice {
        let closesMinutes: Int
        let timeZone: TimeZone
        let now: () -> Date

        /// True from two hours before the office shuts until it does.
        /// Earlier is noise; later there is no stamp left to be had, and a
        /// walker who has already lost it does not need telling.
        ///
        /// Deliberately reads the closing time alone, on the same day: every
        /// value the dataset carries is 08:00–17:00, so `opens` never falls
        /// inside the window and no close comes early enough to wrap past
        /// midnight. An office that did either would need both handled here.
        var isClosingSoon: Bool {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let clock = calendar.dateComponents([.hour, .minute], from: now())
            guard let hour = clock.hour, let minute = clock.minute else { return false }
            let minutesNow = hour * 60 + minute
            return minutesNow >= closesMinutes - HonorTuning.stampNoticeMinutes && minutesNow < closesMinutes
        }
    }

    struct Gates: Equatable {
        var paused = false
        var meditating = false
        var recording = false
        var externalAudio = false
        /// A call, or an alarm: the audio is away, for as long as it takes.
        var onCall = false
        var isClosed: Bool { isClosedByWalk || onCall }
        var isClosedByWalk: Bool { paused || meditating || recording || externalAudio }

        func closesOne(openIn before: Gates) -> Bool {
            paused && !before.paused || meditating && !before.meditating
                || recording && !before.recording || externalAudio && !before.externalAudio
                || onCall && !before.onCall
        }
    }

    private let moments: [WayMoment]
    private let geometry: WayGeometry
    private let voicesEnabled: Bool
    private var reached: Set<String> = []
    private var queue: [WayMoment] = []
    private(set) var playing: WayMoment?
    /// Paused by a gate. The walker's own pause is `isWalkerPause`.
    private(set) var isVoicePaused = false
    private var lastGates = Gates()
    /// Where the walker was when the call now on began.
    private var callPlace: CLLocation?
    /// The player holds a voice the walker started, which never came from
    /// the queue: a replay, or their own reply.
    private var isWalkerPlay = false
    /// The walker paused the voice. A gate that reopens leaves it paused.
    private var isWalkerPause = false
    private let marks: [WayMark]
    private var firedMarks: Set<String> = []
    /// Active seconds at the last water caption; nil means the first is
    /// free. Water's own, so a fountain no longer holds a temple for an
    /// hour, nor a temple a fountain.
    private var lastWaterSeconds: TimeInterval?
    /// Active seconds at the last notice of either kind, read only for the
    /// short gap that keeps two notices off the caption line at once. That
    /// minute can still cost one of them: a fountain under about 80 m ahead
    /// when the other notice speaks is passed before the minute is up, and a
    /// temple 1.00–1.08 km ahead is inside the kilometre by then.
    private var lastNoticeSeconds: TimeInterval?
    private let stamp: StampOffice?
    /// The stamp temples among the moments, in the order they are passed.
    /// Empty whenever the route states no hours, so the scan below has
    /// nothing to scan on every Way but Shikoku's.
    private let fudasho: [WayMoment]
    private var firedStamps: Set<String> = []
    /// Active seconds at the last temple notice; nil means the first is free.
    private var lastStampSeconds: TimeInterval?

    init(moments: [WayMoment], marks: [WayMark] = [], geometry: WayGeometry, voicesEnabled: Bool,
         stamp: StampOffice? = nil) {
        // A tiebreak on id keeps ordering deterministic when two moments
        // share a frac — the same rule `WayImporter` sorts by.
        self.moments = moments.sorted { $0.frac == $1.frac ? $0.id < $1.id : $0.frac < $1.frac }
        // Only on-way water speaks: a fountain 250 m off the trail is a
        // detour, not a drink. Filtering once here keeps the per-fix scan to
        // the handful that could ever fire.
        self.marks = marks
            .filter { $0.kind == .water && $0.offLineMeters <= HonorTuning.onWayMeters }
            .sorted { $0.frac < $1.frac }
        self.geometry = geometry
        self.voicesEnabled = voicesEnabled
        self.stamp = stamp
        self.fudasho = stamp == nil ? [] : self.moments.filter { $0.templeNumber != nil }
    }

    mutating func update(
        location: CLLocationCoordinate2D,
        progressFrac: Double,
        gates: Gates,
        isStationary: Bool,
        activeSeconds: TimeInterval = 0,
        isOnWay: Bool = true
    ) -> [Action] {
        var actions: [Action] = []
        let here = CLLocation(latitude: location.latitude, longitude: location.longitude)

        for moment in moments where !reached.contains(moment.id) {
            guard progressFrac >= moment.frac - HonorTuning.momentFracTolerance else { continue }
            let radius = moment.isVoice ? HonorTuning.voiceRadiusMeters : HonorTuning.momentRadiusMeters
            guard here.distance(from: place(of: moment)) <= radius else { continue }
            reached.insert(moment.id)
            if moment.isVoice {
                if voicesEnabled { queue.append(moment) }
            } else {
                actions.append(.reached(moment))
            }
        }

        // Abandon voices the walker has left far behind, but never while a
        // voice is playing: listening to a long musing carries the walker
        // hundreds of metres, and the next voice must still be waiting. For
        // the same reason a call counts only once it has carried them as far
        // again: a ring declined costs nobody the rest of a voice.
        callPlace = gates.onCall ? callPlace ?? here : nil
        let isFarIntoCall = callPlace.map { here.distance(from: $0) > HonorTuning.voiceDropMeters } ?? false
        if !isStationary, playing == nil || isVoicePaused && (gates.isClosedByWalk || isFarIntoCall) {
            let dropped = queue.filter { here.distance(from: place(of: $0)) > HonorTuning.voiceDropMeters }
            queue.removeAll { dropped.contains($0) }
            actions += dropped.map { .voiceDropped($0) }
            if let current = playing, isVoicePaused,
               here.distance(from: place(of: current)) > HonorTuning.voiceDropMeters {
                playing = nil
                // A replay on the player is not the voice left behind, and
                // still has its gate to wait for.
                if !isWalkerPlay {
                    isVoicePaused = false
                    isWalkerPause = false
                }
                actions.append(.voiceDropped(current))
            }
        }

        // The temple before the fountain: when both are due on one fix the
        // gap lets only the first speak, and of the two an office about to
        // shut is the one still worth a walker's afternoon.
        actions += stampAhead(progressFrac: progressFrac, activeSeconds: activeSeconds, isOnWay: isOnWay)
        actions += waterAhead(progressFrac: progressFrac, activeSeconds: activeSeconds, isOnWay: isOnWay)
        actions += startNextIfPossible(gates: gates)
        return actions
    }

    mutating func gatesDidChange(_ gates: Gates) -> [Action] {
        // Over a gate already closed the voice plays by the walker's own tap,
        // and only another one closing pauses it.
        let closing = gates.closesOne(openIn: lastGates)
        lastGates = gates
        if playing != nil || isWalkerPlay {
            if closing, !isVoicePaused {
                isVoicePaused = true
                return isWalkerPause ? [] : [.voicePause]
            }
            if !gates.isClosed, isVoicePaused {
                isVoicePaused = false
                // A voice reached behind the gate replaces a replay, as one
                // reached in the open does.
                let next = startNextIfPossible(gates: gates)
                return next.isEmpty && !isWalkerPause ? [.voiceResume] : next
            }
        }
        return startNextIfPossible(gates: gates)
    }

    mutating func voiceDidFinish(gates: Gates) -> [Action] {
        playing = nil
        clearPlayer()
        return startNextIfPossible(gates: gates)
    }

    mutating func walkerDidPlay() {
        clearPlayer()
        isWalkerPlay = true
    }

    mutating func walkerDidPause() { isWalkerPause = true }

    /// Also the walker's word over a closed gate: the voice is playing again,
    /// so the gate has nothing left to give back.
    mutating func walkerDidResume() {
        isWalkerPause = false
        isVoicePaused = false
    }

    private mutating func clearPlayer() {
        isVoicePaused = false
        isWalkerPlay = false
        isWalkerPause = false
    }

    private mutating func startNextIfPossible(gates: Gates) -> [Action] {
        guard playing == nil, !gates.isClosed, !queue.isEmpty else { return [] }
        let next = queue.removeFirst()
        playing = next
        clearPlayer()
        return [.voiceStart(next)]
    }

    /// The nearest unfired water source the walker is about to reach. Never
    /// one already behind them, never off the way, and at most one an hour
    /// of walking — the marks skipped inside the quiet hour stay silent pins.
    private mutating func waterAhead(progressFrac: Double, activeSeconds: TimeInterval, isOnWay: Bool) -> [Action] {
        guard isOnWay, !marks.isEmpty, geometry.totalMeters > 0, isLineFree(at: activeSeconds) else { return [] }
        if let last = lastWaterSeconds, activeSeconds - last < HonorTuning.markQuietSeconds { return [] }
        for mark in marks where !firedMarks.contains(mark.id) {
            let ahead = (mark.frac - progressFrac) * geometry.totalMeters
            guard ahead >= 0 else { continue }
            guard ahead <= HonorTuning.markAheadMeters else { break }
            firedMarks.insert(mark.id)
            lastWaterSeconds = activeSeconds
            lastNoticeSeconds = activeSeconds
            return [.markAhead(mark, meters: ahead)]
        }
        return []
    }

    /// The nearest stamp temple still far enough ahead to be a choice, in the
    /// last two hours its office is open. Once per temple, never one already
    /// behind, and never off the way — where progress is stale and the
    /// distance would be a guess.
    ///
    /// Temples keep ten minutes between them, not water's hour, which held a
    /// 16:10 notice's successor past 17:00. Only the nearest choice may speak,
    /// once, so the next also waits until the walker is within a kilometre of
    /// the one already named.
    ///
    /// A fact and never a forecast: what the office does and how far it is,
    /// for the walker to judge their own pace against. An arrival time drawn
    /// from a few minutes of walking would read a lunch stop as a finished
    /// day, and a confident wrong call costs more than silence.
    private mutating func stampAhead(progressFrac: Double, activeSeconds: TimeInterval, isOnWay: Bool) -> [Action] {
        guard isOnWay, !fudasho.isEmpty, geometry.totalMeters > 0, let stamp,
              isLineFree(at: activeSeconds), stamp.isClosingSoon else { return [] }
        if let last = lastStampSeconds, activeSeconds - last < HonorTuning.stampQuietSeconds { return [] }
        for temple in fudasho {
            let ahead = (temple.frac - progressFrac) * geometry.totalMeters
            // Behind them, or close enough that the walk has already decided.
            guard ahead >= HonorTuning.stampMinAheadMeters else { continue }
            // The nearest choice, already named: the next is not news yet.
            guard !firedStamps.contains(temple.id) else { return [] }
            firedStamps.insert(temple.id)
            lastStampSeconds = activeSeconds
            lastNoticeSeconds = activeSeconds
            return [.stampAhead(temple, meters: ahead)]
        }
        return []
    }

    /// One notice on the caption line at a time, whatever its kind.
    private func isLineFree(at activeSeconds: TimeInterval) -> Bool {
        guard let last = lastNoticeSeconds else { return true }
        return activeSeconds - last >= HonorTuning.noticeGapSeconds
    }

    private func place(of moment: WayMoment) -> CLLocation {
        if let at = moment.at { return CLLocation(latitude: at.lat, longitude: at.lon) }
        let c = geometry.coordinate(atFrac: moment.frac)
        return CLLocation(latitude: c.latitude, longitude: c.longitude)
    }
}
