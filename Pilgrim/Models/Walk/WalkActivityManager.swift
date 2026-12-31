import ActivityKit
import CoreLocation
import UIKit

/// Only ever used from the main thread.
final class WalkActivityManager {

    static let shared = WalkActivityManager()
    private var currentActivity: Activity<WalkActivityAttributes>?
    private var lastDistanceUpdate: Double = 0
    private var lastUpdateDate: Date = .distantPast
    private var lastIsMeditating = false
    private var lastIsRecordingVoice = false
    private var lastSeekGlance: SeekGlanceState?
    private var lastHonorGlance: HonorGlanceState?
    static let distanceThreshold: Double = 15
    static let timeThreshold: TimeInterval = 15
    /// The walker on the scroll takes two seconds for their steps, and an update in the middle of them makes them vanish. Whatever comes
    /// sooner waits for the next second in which this is over.
    static let steppingTime: TimeInterval = 2.5
    /// Seek updates arrive on ~100 m bucket changes, so the dead-process
    /// net must outlive the longest plausible gap between buckets (~3 min
    /// at a slow walk) — the wander 45 s net would mark live seeks stale.
    static let seekStaleInterval: TimeInterval = 180

    /// The system ends an activity after eight hours. A new one can only begin while the app is open, so any that is half as old is
    /// followed by another then, and seldom gets that far.
    static let longestLife: TimeInterval = 8 * 3600
    /// How long the walker stands at the house after a walk.
    static let homecoming: TimeInterval = 30 * 60

    private var begun = Date.distantPast
    private var lastState: WalkActivityAttributes.ContentState?
    /// Somebody swiped it away, and does not want another.
    private var isUnwanted = false
    private var watching: Task<Void, Never>?
    /// With Ink on: the walk as a picture scroll.
    private var scroller: InkTileKeeper?
    private var wakefulness = UIBackgroundTaskIdentifier.invalid
    private var waiting: Task<Void, Never>?, homeward: Task<Void, Never>?

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.renew()
            self?.tidy()
        }
        // The walk on the tile may be the one that is gone.
        NotificationCenter.default.addObserver(forName: EmakiShelf.forgot, object: nil, queue: .main) { [weak self] _ in
            self?.forgetFinished()
        }
    }

    /// Pure gating decision: push on meaningful movement, a flag flip, a
    /// changed seek or honor glance (each naturally coarse), or the
    /// periodic floor as fallback.
    static func shouldPush(
        movedMeters: Double,
        flagsChanged: Bool,
        seekGlanceChanged: Bool,
        honorGlanceChanged: Bool = false,
        secondsSinceLastPush: TimeInterval,
        isScroll: Bool = false
    ) -> Bool {
        if isScroll, secondsSinceLastPush < steppingTime { return false }
        return movedMeters >= distanceThreshold
            || flagsChanged
            || seekGlanceChanged
            || honorGlanceChanged
            || secondsSinceLastPush >= timeThreshold
    }

    static func shouldRenew(age: TimeInterval, isAlive: Bool, isUnwanted: Bool) -> Bool {
        !isUnwanted && age >= (isAlive ? longestLife / 2 : longestLife)
    }

    // MARK: - The scroll

    /// While somebody gets ready, so that there is something to see from the first step on.
    func prepareScroll(mode: WalkMode, near place: CLLocationCoordinate2D?) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard currentActivity == nil, UserPreferences.inkEnabled.value, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        scroller?.stop()
        let keeper = InkTileKeeper(walk: Int(Date().timeIntervalSince1970), isImperial: UserPreferences.distanceMeasurementType.safeValue == .miles)
        keeper.prepare(mode: mode, near: place, keeping: Set(Activity<WalkActivityAttributes>.activities.compactMap(\.attributes.scroll)))
        scroller = keeper
    }

    // MARK: - A walk

    func start(walkStartDate: Date, intention: String?, mode: WalkMode = .wander, near place: CLLocationCoordinate2D? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if scroller == nil { prepareScroll(mode: mode, near: place) }
        let scroller = UserPreferences.inkEnabled.value ? scroller : nil
        end(isBeginning: true)
        self.scroller = scroller

        let isImperial = UserPreferences.distanceMeasurementType.safeValue == .miles
        var attributes = WalkActivityAttributes(
            walkStartDate: walkStartDate,
            intention: intention,
            isImperial: isImperial
        )
        attributes.scroll = scroller?.walk
        var initialState = WalkActivityAttributes.ContentState(
            activeDurationSeconds: 0,
            walkTimerStart: walkStartDate,
            distanceMeters: 0,
            meditationTimerStart: nil,
            talkTimerStart: nil,
            isMeditating: false,
            isRecordingVoice: false
        )
        initialState.tile = scroller?.next(meters: 0, isMeditating: false, isSpeaking: false, seek: nil, honor: nil, near: place)

        lastDistanceUpdate = 0
        lastUpdateDate = Date()
        lastIsMeditating = false
        lastIsRecordingVoice = false
        lastSeekGlance = nil
        lastHonorGlance = nil
        isUnwanted = false
        begin(attributes, initialState)
    }

    private func begin(_ attributes: WalkActivityAttributes, _ state: WalkActivityAttributes.ContentState) {
        do {
            let activity = try Activity<WalkActivityAttributes>.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil), pushType: nil)
            (currentActivity, lastState, begun) = (activity, state, Date())
            watch(activity)
        } catch {
            print("[WalkActivity] Failed to start: \(error)")
        }
    }

    private func watch(_ activity: Activity<WalkActivityAttributes>) {
        watching?.cancel()
        let begun = begun
        watching = Task { @MainActor [weak self] in
            for await state in activity.activityStateUpdates where state == .dismissed {
                if !Task.isCancelled, Date().timeIntervalSince(begun) < Self.longestLife { self?.isUnwanted = true }
            }
        }
    }

    /// On a long day the tile is followed by another, which shows the same.
    private func renew() {
        guard let old = currentActivity, let state = lastState, waiting == nil else { return }
        let isAlive = old.activityState == .active || old.activityState == .stale
        guard Self.shouldRenew(age: Date().timeIntervalSince(begun), isAlive: isAlive, isUnwanted: isUnwanted) else { return }
        watching?.cancel()
        begin(old.attributes, state)
        guard currentActivity?.id != old.id else { return watch(old) }
        Task { await old.end(nil, dismissalPolicy: .immediate) }
    }

    func update(
        activeDuration: TimeInterval,
        walkTimerStart: Date?,
        distanceMeters: Double,
        meditationTimerStart: Date?,
        talkTimerStart: Date?,
        isMeditating: Bool,
        isRecordingVoice: Bool,
        seek: SeekGlanceState? = nil,
        honor: HonorGlanceState? = nil,
        near place: CLLocationCoordinate2D? = nil
    ) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let activity = currentActivity else { return }
        if scroller != nil, !UserPreferences.inkEnabled.value {
            // Switched off on the way, and from here on the tile is as it is without.
            scroller?.stop()
            scroller = nil
        }

        let stateChanged = isMeditating != lastIsMeditating
            || isRecordingVoice != lastIsRecordingVoice

        guard Self.shouldPush(
            movedMeters: abs(distanceMeters - lastDistanceUpdate),
            flagsChanged: stateChanged || scroller?.isWaiting ?? false,
            seekGlanceChanged: seek != lastSeekGlance,
            honorGlanceChanged: honor != lastHonorGlance,
            secondsSinceLastPush: Date().timeIntervalSince(lastUpdateDate),
            isScroll: scroller != nil
        ) else { return }

        lastDistanceUpdate = distanceMeters
        lastUpdateDate = Date()
        lastIsMeditating = isMeditating
        lastIsRecordingVoice = isRecordingVoice
        lastSeekGlance = seek
        lastHonorGlance = honor

        var state = WalkActivityAttributes.ContentState(
            activeDurationSeconds: activeDuration,
            walkTimerStart: walkTimerStart,
            distanceMeters: distanceMeters,
            meditationTimerStart: meditationTimerStart,
            talkTimerStart: talkTimerStart,
            isMeditating: isMeditating,
            isRecordingVoice: isRecordingVoice,
            seek: seek,
            honor: honor
        )

        state.tile = scroller?.next(meters: distanceMeters, isMeditating: isMeditating, isSpeaking: isRecordingVoice, seek: seek, honor: honor, near: place)
        lastState = state

        let staleInterval = seek != nil ? Self.seekStaleInterval : Self.timeThreshold * 3
        let staleDate = Date().addingTimeInterval(staleInterval)

        Task {
            await activity.update(
                ActivityContent(state: state, staleDate: staleDate)
            )
        }
    }

    // MARK: - Coming home

    /// The walk is over and is being saved. With Ink on the walker goes home, and `arrive` says which walk it was.
    func finish(distanceMeters: Double) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let activity = currentActivity, let scroller, var state = lastState else { return end() }
        // Whoever locks the phone at once would otherwise stop the app in the middle of the way home.
        stayAwake()
        // The last update is a few seconds old.
        if let start = state.walkTimerStart { state.activeDurationSeconds = max(state.activeDurationSeconds, Date().timeIntervalSince(start)) }
        state.distanceMeters = max(state.distanceMeters, distanceMeters)
        (state.walkTimerStart, state.meditationTimerStart, state.talkTimerStart) = (nil, nil, nil)
        (state.isMeditating, state.isRecordingVoice, state.seek, state.honor) = (false, false, nil, nil)
        state.tile = scroller.home()
        lastState = state
        let content = ActivityContent(state: state, staleDate: nil), steps = Self.steppingTime - Date().timeIntervalSince(lastUpdateDate)
        homeward = Task {
            if steps > 0 { try? await Task.sleep(for: .seconds(steps)) }
            await activity.update(content)
        }
        // Without a saved walk there is nothing to come home from.
        waiting = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { self?.end() }
        }
    }

    func arrive(_ walk: UUID?) {
        guard let activity = currentActivity, waiting != nil, let walk, var state = lastState else { return end() }
        state.finished = walk
        let content = ActivityContent(state: state, staleDate: nil), until = Date().addingTimeInterval(Self.homecoming)
        let homeward = homeward
        rest()
        Task {
            // They are still on their way through the last scene.
            await homeward?.value
            try? await Task.sleep(for: .seconds(Self.steppingTime))
            await activity.end(content, dismissalPolicy: .after(until))
            await MainActor.run { self.sleep() }
        }
    }

    private func stayAwake() {
        guard wakefulness == .invalid else { return }
        wakefulness = UIApplication.shared.beginBackgroundTask { [weak self] in self?.sleep() }
    }

    private func sleep() {
        guard wakefulness != .invalid else { return }
        UIApplication.shared.endBackgroundTask(wakefulness)
        wakefulness = .invalid
    }

    /// Somebody touched it, and is with their walk now.
    func welcomeBack() { forgetFinished() }

    /// Pictures go with the tile that showed them.
    private func tidy() {
        let shown = Activity<WalkActivityAttributes>.activities.filter { $0.activityState != .dismissed }.compactMap(\.attributes.scroll)
        InkHomeShelf.standard.tidyScenes(keeping: Set(shown + [scroller?.walk].compactMap { $0 }))
    }

    private func rest() {
        waiting?.cancel()
        watching?.cancel()
        scroller?.stop()
        (currentActivity, lastState, waiting, watching, homeward, scroller) = (nil, nil, nil, nil, nil, nil)
    }

    private func forgetFinished() {
        for activity in Activity<WalkActivityAttributes>.activities where activity.content.state.finished != nil {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
                await MainActor.run { self.tidy() }
            }
        }
    }

    /// One that came home stays its half hour, unless another walk begins.
    func end(isBeginning: Bool = false) {
        dispatchPrecondition(condition: .onQueue(.main))
        rest()

        // Enumerate iOS's authoritative list of activities, not just the
        // one we remember. On a normal walk-end the tracked activity is
        // one of them and gets the frozen final state. If the app crashed
        // or was force-quit mid-walk, iOS may still be showing an orphan
        // activity that our in-memory manager has no reference to. Ending
        // all of them guarantees the lock screen is clean.
        let activities = Activity<WalkActivityAttributes>.activities.filter { isBeginning || $0.content.state.finished == nil }
        guard !activities.isEmpty else { return sleep() }

        Task {
            for activity in activities {
                // Freeze timer starts + transient flags so the final
                // frame the user sees (before dismissal) reads as
                // "finished" rather than "still counting up."
                let frozenState = WalkActivityAttributes.ContentState(
                    activeDurationSeconds: activity.content.state.activeDurationSeconds,
                    walkTimerStart: nil,
                    distanceMeters: activity.content.state.distanceMeters,
                    meditationTimerStart: nil,
                    talkTimerStart: nil,
                    isMeditating: false,
                    isRecordingVoice: false
                )
                await activity.end(
                    ActivityContent(state: frozenState, staleDate: nil),
                    dismissalPolicy: .immediate
                )
            }
            await MainActor.run {
                self.tidy()
                self.sleep()
            }
        }
    }

    /// Ends every Live Activity of this type, regardless of whether the
    /// manager tracks it. Call on app launch to clean up orphans left
    /// behind by a crash, force-quit, or OOM kill — any activity still
    /// alive at launch time is necessarily stale because the session that
    /// created it is no longer running. Safe to call when no activities
    /// exist (no-op).
    func endAllStaleActivities() {
        dispatchPrecondition(condition: .onQueue(.main))
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // One that came home has ended already and goes by itself.
        let activities = Activity<WalkActivityAttributes>.activities.filter { $0.content.state.finished == nil }
        guard !activities.isEmpty else { return }

        let suffix = activities.count == 1 ? "activity" : "activities"
        print("[WalkActivity] Cleaning up \(activities.count) stale \(suffix) at launch")
        rest()

        Task {
            for activity in activities {
                await activity.end(
                    ActivityContent(state: activity.content.state, staleDate: nil),
                    dismissalPolicy: .immediate
                )
            }
        }
    }
}
