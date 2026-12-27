import AVFoundation
import Combine
import Foundation

protocol WayVoicePlaying: AnyObject {
    var onFinished: (() -> Void)? { get set }
    /// `volume` is the voice's target level; the caller halves it for ambience.
    func play(url: URL, volume: Float)
    func pause()
    func resume()
    func stop()
    /// Moves the playing voice to `fraction` of its length; a no-op with no voice loaded.
    func seek(toFraction fraction: Double)
    /// Applies to the current voice and every one after it in this run.
    func setRate(_ rate: Float)
}

/// Plays one Way voice at a time. Modeled on AudioPriorityQueue, not on the
/// settings preview player: it ducks the soundscape, waits for a guide
/// prompt to finish before starting, and holds community whispers while
/// it plays. Consumer "honor-voice"; deactivated in every exit path.
final class WayVoicePlayer: NSObject, ObservableObject, WayVoicePlaying, AVAudioPlayerDelegate {

    static let shared = WayVoicePlayer()

    @Published private(set) var isPlayingWayVoice = false
    @Published private(set) var elapsedSeconds: TimeInterval = 0
    /// The walker's chosen speed, kept across the voices of one walk.
    @Published private(set) var playbackRate: Float = 1
    var onFinished: (() -> Void)?

    static let rates: [Float] = [1, 1.25, 1.5, 2]

    private var player: AVAudioPlayer?
    private var pending: (url: URL, volume: Float)?
    private var preDuckVolume: Float?
    /// The caller's word on the newest voice, playing or still pending. Only
    /// `resume()` or another voice takes it back: a prompt or a call ending
    /// never does.
    private var isPaused = false
    /// The voice was silenced by a prompt or a call, not by the caller, and
    /// sounds again once neither is in the way.
    private var isHeld = false
    private var isInterrupted = false
    private var isBlocked: Bool { voiceGuide.isPlaying || isInterrupted }
    private var elapsedTimer: Timer?
    private var cancellables: [AnyCancellable] = []
    private let coordinator = AudioSessionCoordinator.shared
    private let soundscape = SoundscapePlayer.shared
    private let voiceGuide = VoiceGuidePlayer.shared

    override init() {
        super.init()
        voiceGuide.playbackDidFinish
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.release() }
            .store(in: &cancellables)
        coordinator.addInterruptionObserver(id: "honor-voice") { [weak self] in self?.handleInterruption($0) }
    }

    deinit { elapsedTimer?.invalidate() }

    func play(url: URL, volume: Float) {
        if isBlocked {
            pending = (url, volume)
            isPaused = false
            return
        }
        start(url: url, volume: volume)
    }

    func pause() {
        isPaused = true
        isHeld = false
        silence()
    }

    /// Resumed behind a prompt or a call, the voice waits for its end.
    func resume() {
        isPaused = false
        isHeld = player != nil
        release()
    }

    /// Hands a starting guide prompt the soundscape level this player ducked
    /// FROM, so the guide's own restore lands on the walker's level instead
    /// of on this duck — exactly one owner of the duck at a time. A voice
    /// that is actually speaking is also held for the length of the prompt
    /// and resumed when it ends; a voice the walker paused is left paused.
    /// `isPlayingWayVoice` deliberately stays true either way: a whisper
    /// waiting on this voice must keep waiting.
    func pauseForGuide() -> Float? {
        guard player != nil else { return nil }
        if player?.isPlaying == true {
            silence()
            isHeld = true
        }
        let inherited = preDuckVolume
        preDuckVolume = nil
        return inherited
    }

    func stop() {
        pending = nil
        player?.stop()
        finish(notify: false)
    }

    func seek(toFraction fraction: Double) {
        guard let player, player.duration > 0 else { return }
        player.currentTime = min(max(0, fraction), 0.999) * player.duration
        elapsedSeconds = player.currentTime
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        player?.rate = rate
    }

    /// The delegate hands back the exact `AVAudioPlayer` it was invoked on;
    /// `stop()`/`start()` always nil or replace `player` first, so a callback
    /// that lands after either is guaranteed to fail the identity check.
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, player === self.player else { return }
            self.finish(notify: true)
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, player === self.player else { return }
            self.finish(notify: true)
        }
    }

    /// AVAudioPlayer stays silent after a call unless it is played again.
    /// `shouldResume` is not asked: a voice mixes with whatever plays now, and
    /// one left silent would keep every later voice waiting.
    func handleInterruption(_ event: AudioSessionCoordinator.InterruptionEvent) {
        switch event {
        case .began:
            isInterrupted = true
            guard player != nil, !isPaused else { return }
            silence()
            isHeld = true
        case .ended, .presumedOver:
            isInterrupted = false
            release()
        }
    }

    // MARK: - Private

    private func start(url: URL, volume: Float) {
        // Between two voices in one run the session stays activated and the
        // soundscape stays ducked from the ORIGINAL level: releasing and
        // re-ducking here was an audible swell plus session churn every few
        // hundred metres.
        pending = nil
        player?.stop()
        finish(notify: false, releaseSession: false)
        AudioPriorityQueue.shared.interruptForWayVoice()
        if preDuckVolume == nil {
            preDuckVolume = soundscape.currentTargetVolume
            soundscape.setVolume(Float(UserPreferences.voiceGuideDuckLevel.value), animated: true)
        }
        coordinator.activate(for: .playbackOnly, consumer: "honor-voice")
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.volume = volume
            // Rate must be enabled before the player is prepared or it stays 1×.
            p.enableRate = true
            p.rate = playbackRate
            p.prepareToPlay()
            guard p.play() else {
                finish(notify: true)
                return
            }
            player = p
            isPlayingWayVoice = true
            elapsedSeconds = 0
            startElapsedTimer()
        } catch {
            print("[WayVoicePlayer] playback error: \(error)")
            finish(notify: true)
        }
    }

    /// A prompt or a call ended, or the caller resumed. A prompt that replaced
    /// another one emits too, so this re-checks before acting. A newer voice
    /// waiting supersedes the held one, as it would a playing one.
    private func release() {
        guard !isBlocked, !isPaused else { return }
        if let pending {
            start(url: pending.url, volume: pending.volume)
        } else if isHeld {
            isHeld = false
            sound()
        }
    }

    private func sound() {
        guard let player else { return }
        // A prompt that took the duck over has since given the soundscape its
        // level back.
        if preDuckVolume == nil {
            preDuckVolume = soundscape.currentTargetVolume
            soundscape.setVolume(Float(UserPreferences.voiceGuideDuckLevel.value), animated: true)
        }
        guard player.play() else {
            finish(notify: true)
            return
        }
        startElapsedTimer()
    }

    private func silence() {
        player?.pause()
        elapsedTimer?.invalidate()
    }

    private func startElapsedTimer() {
        elapsedTimer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let player = self.player else { return }
            self.elapsedSeconds = player.currentTime
        }
        RunLoop.main.add(timer, forMode: .common)
        elapsedTimer = timer
    }

    /// `releaseSession: false` is the one-run case — `start()` retiring the
    /// previous voice before the next one begins. Every other exit gives the
    /// soundscape and the session back.
    private func finish(notify: Bool, releaseSession: Bool = true) {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        player = nil
        elapsedSeconds = 0
        isPlayingWayVoice = false
        isPaused = false
        isHeld = false
        if releaseSession {
            if let volume = preDuckVolume {
                soundscape.setVolume(volume, animated: true)
                preDuckVolume = nil
            }
            coordinator.deactivate(consumer: "honor-voice")
        }
        if notify { onFinished?() }
    }
}

#if DEBUG
extension WayVoicePlayer {
    var _test_isSounding: Bool { player?.isPlaying ?? false }
}
#endif
