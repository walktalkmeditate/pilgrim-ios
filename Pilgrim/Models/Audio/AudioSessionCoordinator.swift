import AVFoundation
import CallKit
import Combine
import UIKit

protocol AudioSessionApplying {
    func setCategory(_ category: AVAudioSession.Category, mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions) throws
    func setActive(_ active: Bool, options: AVAudioSession.SetActiveOptions) throws
}

extension AVAudioSession: AudioSessionApplying {}

/// Whether the walker is on the phone. The audio session can't say: iOS lets
/// an app play during a call, and interrupts only one that was playing.
protocol CallWatching: AnyObject {
    var isOnCall: Bool { get }
    /// Called on the main queue.
    var onChange: ((_ isOnCall: Bool) -> Void)? { get set }
}

final class CallWatcher: NSObject, CallWatching, CXCallObserverDelegate {

    var onChange: ((Bool) -> Void)?
    var isOnCall: Bool { observer.calls.contains { !$0.hasEnded } }
    private let observer = CXCallObserver()

    override init() {
        super.init()
        observer.setDelegate(self, queue: .main)
    }

    func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
        onChange?(isOnCall)
    }
}

final class AudioSessionCoordinator {

    static let shared = AudioSessionCoordinator()

    enum Mode {
        case idle
        /// Sound that nobody asked for: the phone's silent switch silences it.
        case ambient
        case playbackOnly
        case recordingOnly
        case recordAndPlay
    }

    enum InterruptionEvent: Equatable {
        case began
        case ended(shouldResume: Bool)
        /// The call is over, but iOS hasn't said the interruption is. It still
        /// may, with its word on resuming.
        case presumedOver
    }

    private(set) var currentMode: Mode = .idle
    private var consumerModes: [String: Mode] = [:]
    private var interruptionObservers: [String: (InterruptionEvent) -> Void] = [:]
    private var isInterrupted = false
    private var interruptionGeneration = 0
    private var isOnCall: Bool
    /// Whether a call or the like has the audio now, on the main queue.
    let interrupted = CurrentValueSubject<Bool, Never>(false)
    /// Whether a call is on, on the main queue, though iOS need not have
    /// interrupted anything for it.
    let onCall = CurrentValueSubject<Bool, Never>(false)
    private let session: AudioSessionApplying
    private let calls: CallWatching
    private let queue = DispatchQueue(label: "AudioSessionCoordinator")

    /// How long `didBecomeActive` waits for a real `.ended` before falling back
    /// to a no-resume recovery. On a quick return (decline a call) iOS delivers
    /// both notifications within the same run-loop tick; the real `.ended`
    /// (which may carry `shouldResume: true`) must win.
    private let didBecomeActiveFallbackDelay: DispatchTimeInterval = .milliseconds(400)

    /// How long a call's `.ended` is awaited once the call is over. Past that
    /// it is presumed: with the phone in a pocket, nothing else would end it.
    private let callEndGrace: DispatchTimeInterval = .seconds(2)

    init(session: AudioSessionApplying = AVAudioSession.sharedInstance(), calls: CallWatching = CallWatcher()) {
        self.session = session
        self.calls = calls
        isOnCall = calls.isOnCall
        onCall.value = isOnCall
        calls.onChange = { [weak self] in self?.callDidChange(isOnCall: $0) }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    func activate(for mode: Mode, consumer: String) {
        queue.sync {
            consumerModes[consumer] = mode
            applyResolvedModeLocked()
        }
    }

    func deactivate(consumer: String) {
        queue.sync {
            guard consumerModes.removeValue(forKey: consumer) != nil else { return }
            applyResolvedModeLocked()
        }
    }

    /// Register with a stable id; re-registering the same id replaces the
    /// previous handler (so per-walk components don't accumulate). Events are
    /// delivered on the main queue with no coordinator lock held, so handlers
    /// may freely call activate/deactivate.
    func addInterruptionObserver(id: String, handler: @escaping (InterruptionEvent) -> Void) {
        queue.sync { interruptionObservers[id] = handler }
    }

    func removeInterruptionObserver(id: String) {
        queue.sync { _ = interruptionObservers.removeValue(forKey: id) }
    }

    // MARK: - Interruptions

    @objc private func handleInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        switch type {
        case .began:
            interruptionDidBegin()
        case .ended:
            let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsValue).contains(.shouldResume)
            interruptionDidEnd(shouldResume: shouldResume)
        @unknown default:
            break
        }
    }

    private func interruptionDidBegin() {
        broadcast(.began) {
            self.isInterrupted = true
            self.interruptionGeneration += 1
        }
    }

    private func presumeOverUnlessOnCall() {
        guard isInterrupted, !isOnCall else { return }
        isInterrupted = false
        apply(resolvedMode(), force: true)
        deliver(.presumedOver, to: Array(interruptionObservers.values))
    }

    /// Only iOS begins an interruption, so a call it never announced leaves
    /// the session alone.
    private func callDidChange(isOnCall: Bool) {
        onCall.value = isOnCall
        queue.sync {
            self.isOnCall = isOnCall
            guard !isOnCall, isInterrupted else { return }
            let generation = interruptionGeneration
            queue.asyncAfter(deadline: .now() + callEndGrace) { [weak self] in
                guard let self, self.interruptionGeneration == generation else { return }
                self.presumeOverUnlessOnCall()
            }
        }
    }

    private func interruptionDidEnd(shouldResume: Bool) {
        broadcast(.ended(shouldResume: shouldResume)) {
            self.isInterrupted = false
            self.apply(self.resolvedMode(), force: true)
        }
        print("[AudioSessionCoordinator] Interruption ended (shouldResume: \(shouldResume))")
    }

    /// Apple documents that `.ended` is not always delivered (e.g. the user
    /// leaves for the interrupting app and returns much later). When the app
    /// becomes active while still interrupted, recover — but defer briefly so a
    /// near-simultaneous real `.ended` (the quick-return case, which may carry
    /// `shouldResume: true`) wins. Without the deferral, the fallback's
    /// `shouldResume: false` broadcast suppresses the legitimate resume and a
    /// consumer like the soundscape stays silent for the rest of the session.
    @objc private func handleDidBecomeActive() {
        let generation: Int? = queue.sync {
            isInterrupted ? interruptionGeneration : nil
        }
        guard let generation else { return }
        queue.asyncAfter(deadline: .now() + didBecomeActiveFallbackDelay) { [weak self] in
            self?.applyInterruptionFallback(generation: generation)
        }
    }

    /// Fires only if the captured interruption is still unresolved — a real
    /// `.ended` that arrived in the meantime cleared `isInterrupted` (and a new
    /// interruption bumped the generation), making this a no-op.
    private func applyInterruptionFallback(generation: Int) {
        queue.sync {
            // The walker may have opened the app to read the map while talking.
            guard isInterrupted, interruptionGeneration == generation, !isOnCall else { return }
            isInterrupted = false
            apply(resolvedMode(), force: true)
            deliver(.ended(shouldResume: false), to: Array(interruptionObservers.values))
        }
    }

    /// Runs `stateChange` and snapshots observers under the lock, then
    /// delivers the event outside it — a handler that reacts by calling
    /// activate/deactivate re-enters through `queue.sync` without deadlock.
    private func broadcast(_ event: InterruptionEvent, stateChange: () -> Void) {
        let observers: [(InterruptionEvent) -> Void] = queue.sync {
            stateChange()
            return Array(interruptionObservers.values)
        }
        deliver(event, to: observers)
    }

    private func deliver(_ event: InterruptionEvent, to observers: [(InterruptionEvent) -> Void]) {
        DispatchQueue.main.async {
            self.interrupted.value = event == .began
            for observer in observers { observer(event) }
        }
    }

    // MARK: - Arbitration

    /// Applied mode is the join of all live consumers' requirements:
    ///
    /// | live consumer modes                            | session state applied                  |
    /// |------------------------------------------------|----------------------------------------|
    /// | none                                           | inactive (idle)                        |
    /// | ambient only                                   | .ambient                               |
    /// | playbackOnly, with ambient or without          | .playback + .mixWithOthers             |
    /// | recordingOnly only                             | .playAndRecord (speaker, BT-HFP)       |
    /// | recordAndPlay, or recordingOnly + playbackOnly | .playAndRecord + all options           |
    ///
    /// The mixed row is why this is a join and not a pure max: a
    /// `recordAndPlay > recordingOnly > playbackOnly` ladder would resolve
    /// {recordingOnly, playbackOnly} to recordingOnly and drop .mixWithOthers
    /// out from under the live playback consumer.
    private func resolvedMode() -> Mode {
        let modes = Set(consumerModes.values)
        let needsRecording = modes.contains(.recordingOnly) || modes.contains(.recordAndPlay)
        let needsMixedPlayback = modes.contains(.playbackOnly) || modes.contains(.recordAndPlay)
        switch (needsRecording, needsMixedPlayback) {
        case (true, true): return .recordAndPlay
        case (true, false): return .recordingOnly
        case (false, true): return .playbackOnly
        case (false, false): return modes.contains(.ambient) ? .ambient : .idle
        }
    }

    private func applyResolvedModeLocked() {
        // Between .began and .ended another app owns the session —
        // setActive(true) would fail and must not run. The consumer map keeps
        // tracking the desired state; .ended (or app re-activation when
        // .ended never arrives) applies it.
        guard !isInterrupted else { return }
        apply(resolvedMode())
    }

    private func apply(_ mode: Mode, force: Bool = false) {
        guard force || mode != currentMode else { return }
        currentMode = mode

        do {
            switch mode {
            case .idle:
                try session.setActive(false, options: .notifyOthersOnDeactivation)
            case .ambient:
                try session.setCategory(.ambient, mode: .default, options: [])
                try session.setActive(true, options: [])
            case .playbackOnly:
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            case .recordingOnly:
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
                try session.setActive(true, options: [])
            case .recordAndPlay:
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
                try session.setActive(true, options: [])
            }
        } catch {
            print("[AudioSessionCoordinator] Failed to apply mode \(mode): \(error)")
        }
    }
}

#if DEBUG
extension AudioSessionCoordinator {

    func _test_isConsumerActive(_ id: String) -> Bool {
        queue.sync { consumerModes[id] != nil }
    }

    /// The moment after a call has ended, with no `.ended` by then.
    func _test_callEndGraceElapsed() {
        queue.sync { presumeOverUnlessOnCall() }
    }

    func _test_simulateInterruptionBegan() {
        interruptionDidBegin()
    }

    func _test_simulateInterruptionEnded(shouldResume: Bool) {
        interruptionDidEnd(shouldResume: shouldResume)
    }

    /// Synchronous equivalent of `didBecomeActive` firing AND its fallback timer
    /// elapsing with no intervening real `.ended` — captures the generation the
    /// way the real handler does, then recovers immediately.
    func _test_simulateDidBecomeActive() {
        guard let generation = _test_captureDidBecomeActiveGeneration() else { return }
        applyInterruptionFallback(generation: generation)
    }

    /// Captures the interruption generation as `didBecomeActive` would, without
    /// scheduling the deferred fallback — lets a test interleave a real `.ended`
    /// before firing the stale fallback via `_test_fireInterruptionFallback`.
    func _test_captureDidBecomeActiveGeneration() -> Int? {
        queue.sync { isInterrupted ? interruptionGeneration : nil }
    }

    func _test_fireInterruptionFallback(generation: Int) {
        applyInterruptionFallback(generation: generation)
    }
}
#endif
