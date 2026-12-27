import Foundation

/// Every Honor threshold in one place. Values from the spec; on-device
/// tuning candidates, not commitments.
enum HonorTuning {
    static let fixAccuracyMeters = 50.0
    static let onWayMeters = 60.0
    static let windowMeters = 300.0
    /// The most of a Way one fix may look ahead over. On a short one,
    /// 300 m reaches round to the closing leg, which passes Begin.
    static let windowMaxFrac = 0.3
    static let backwardTolerance = 0.02
    static let momentFracTolerance = 0.05
    static let reacquireSeconds: TimeInterval = 120
    static let reacquireRetrySeconds: TimeInterval = 10
    static let voiceRadiusMeters = 42.0
    static let momentRadiusMeters = 60.0
    static let voiceDropMeters = 300.0
    static let stationarySpeed = 0.4
    static let softTapMeters = 200.0
    static let softTapSeconds: TimeInterval = 120
    static let arrivalRadiusMeters = 30.0
    static let arrivalMinFrac = 0.9
    static let arrivalMinDistanceRatio = 0.5
    static let arrivalFixCount = SeekEngineTuning.arrivalFixCount
    static let arrivalAccuracyMeters = SeekEngineTuning.arrivalAccuracyMeters
    /// How far the walker moves before the nearest-forty mark selection is
    /// recomputed. A resort of every mark on the stage is not a per-fix job.
    static let markPinRefreshMeters = 200.0
    /// How far before an on-way water source the caption rises.
    static let markAheadMeters = 300.0
    /// The Camino Francés carries a median of eight on-way sources per stage
    /// and 23 on its wettest day; without this the caption would be the
    /// day's loudest voice.
    static let markQuietSeconds: TimeInterval = 3600
    /// The least walking between any two notices on the caption line, water
    /// or temple. The line holds a notice for 20 s; a minute keeps one from
    /// replacing another still being read, or two taps landing together.
    static let noticeGapSeconds: TimeInterval = 60
    /// How long before the stamp office shuts the notice is worth saying —
    /// from 15:00 for a 17:00 close. Earlier it is a fact about the
    /// afternoon rather than a choice anyone is making.
    static let stampNoticeMinutes = 120
    /// Nearer than this and the temple has stopped being a decision: the
    /// walker is already arriving.
    static let stampMinAheadMeters = 1000.0
    /// The least walking between two temple notices. Shikoku's temples can
    /// stand barely a kilometre apart: on Awa stage-00 from 15.0 km, temple 6
    /// spoke at 1.1 km and temple 7 two minutes later. Across all 40 stages
    /// at 4 km/h, ten minutes removed every pair under ten minutes apart and
    /// cost 1 notice in 3,979; water's hour would hold a 16:10 notice's
    /// successor past 17:00.
    static let stampQuietSeconds: TimeInterval = 600
}
