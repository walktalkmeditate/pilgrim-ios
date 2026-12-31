import ActivityKit
import Foundation

struct WalkActivityAttributes: ActivityAttributes {

    let walkStartDate: Date
    let intention: String?
    let isImperial: Bool
    /// Whose pictures the scroll is made of. Nil with Ink off, and then the tile is as it was before.
    var scroll: Int?

    struct ContentState: Codable, Hashable {
        var activeDurationSeconds: TimeInterval
        var walkTimerStart: Date?
        var distanceMeters: Double
        var meditationTimerStart: Date?
        var talkTimerStart: Date?
        var isMeditating: Bool
        var isRecordingVoice: Bool
        /// nil for wander walks — the payload and rendering stay identical
        /// to pre-seek builds (parity requirement; synthesized Codable
        /// omits the key when nil).
        var seek: SeekGlanceState?
        /// nil for every mode but honor — same omit-when-nil parity as `seek`.
        var honor: HonorGlanceState?
        /// nil with Ink off — same omit-when-nil parity as `seek`.
        var tile: InkTile?
        /// Once it is over and saved: the walk that a touch opens.
        var finished: UUID?
    }
}
