import AVFoundation
import Combine

final class VoiceGuidePlayer: NSObject, AVAudioPlayerDelegate {

    static let shared = VoiceGuidePlayer()

    private var player: AVAudioPlayer?
    private let coordinator = AudioSessionCoordinator.shared
    private let soundscapePlayer = SoundscapePlayer.shared
    private let fileStore = VoiceGuideFileStore.shared

    private var preDuckVolume: Float?
    private var onFinished: (() -> Void)?
    private var lastPromptId: String?
    private var lastPackId: String?
    private var isInterrupted = false

    let playbackDidFinish = PassthroughSubject<Void, Never>()

    /// A prompt a call has silenced is still being spoken as far as anyone
    /// waiting for its end is concerned.
    var isPlaying: Bool { player.map { isInterrupted || $0.isPlaying } ?? false }
    var hasLastPrompt: Bool { lastPromptId != nil }

    override private init() {
        super.init()
        coordinator.addInterruptionObserver(id: "voiceguide") { [weak self] in self?.handleInterruption($0) }
    }

    func play(prompt: VoiceGuidePrompt, packId: String, onFinished: (() -> Void)? = nil) {
        guard let url = fileStore.localURL(for: prompt, packId: packId) else { return }
        lastPromptId = prompt.id
        lastPackId = packId
        startPlayback(url: url, onFinished: onFinished)
    }

    private func startPlayback(url: URL, onFinished: (() -> Void)?) {
        AudioPriorityQueue.shared.interruptForVoiceGuide()
        stop()

        self.onFinished = onFinished

        // A Way voice already speaking is held for the length of this prompt,
        // and hands over the level it ducked FROM — otherwise this player
        // would capture that duck as its own "before", and restoring to it
        // would leave the soundscape quiet for the rest of the walk.
        let inherited = WayVoicePlayer.shared.pauseForGuide()
        let currentVolume = inherited ?? soundscapePlayer.currentTargetVolume
        preDuckVolume = currentVolume
        let duckLevel = Float(UserPreferences.voiceGuideDuckLevel.value)
        soundscapePlayer.setVolume(duckLevel, animated: true)

        coordinator.activate(for: .playbackOnly, consumer: "voiceguide")

        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.volume = Float(UserPreferences.voiceGuideVolume.value)
            p.prepareToPlay()
            // One due during a call is spoken when the call ends.
            if !isInterrupted { p.play() }
            player = p
        } catch {
            print("[VoiceGuidePlayer] Playback error: \(error)")
            restoreAndDeactivate()
            finishPendingCallback()
            playbackDidFinish.send()
        }
    }

    func stop() {
        guard player != nil else { return }
        player?.stop()
        player = nil
        restoreAndDeactivate()
        finishPendingCallback()
        // Every exit path announces the end, not just the natural one: a Way
        // voice or a whisper held behind this prompt is otherwise stranded
        // for the rest of the walk. Subscribers re-check `isPlaying` before
        // acting, so the extra emission a replacing `play()` triggers is
        // harmless.
        playbackDidFinish.send()
    }

    /// A dropped `onFinished` wedges VoiceGuideScheduler's isPlaying latch
    /// forever (the guide goes permanently silent) — every path that ends
    /// playback must hand the pending callback its completion.
    private func finishPendingCallback() {
        let callback = onFinished
        onFinished = nil
        callback?()
    }

    func replayLast() {
        guard let promptId = lastPromptId,
              let packId = lastPackId,
              let pack = VoiceGuideManifestService.shared.pack(byId: packId) else { return }
        let allPrompts = pack.prompts + (pack.meditationPrompts ?? [])
        guard let prompt = allPrompts.first(where: { $0.id == promptId }) else { return }
        play(prompt: prompt, packId: packId)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.player = nil
            self?.restoreAndDeactivate()
            let callback = self?.onFinished
            self?.onFinished = nil
            callback?()
            self?.playbackDidFinish.send()
        }
    }

    /// AVAudioPlayer stays silent after a call unless it is played again. A
    /// prompt that can't come back is ended, so the scheduler and whoever
    /// waits behind it move on. `shouldResume` is not asked: a prompt mixes
    /// with whatever plays now.
    func handleInterruption(_ event: AudioSessionCoordinator.InterruptionEvent) {
        switch event {
        case .began:
            isInterrupted = true
            player?.pause()
        case .ended, .presumedOver:
            isInterrupted = false
            if let player, !player.play() { stop() }
        }
    }

    private func restoreAndDeactivate() {
        if let volume = preDuckVolume {
            soundscapePlayer.setVolume(volume, animated: true)
            preDuckVolume = nil
        }
        coordinator.deactivate(consumer: "voiceguide")
    }

    #if DEBUG
    var _test_isSounding: Bool { player?.isPlaying ?? false }

    /// Test-only hook. Installs a live player and pending callback without
    /// requiring a voice-guide pack file on disk.
    func _test_install(player p: AVAudioPlayer, onFinished: (() -> Void)?) {
        player = p
        self.onFinished = onFinished
    }

    /// Runs the production start path against a file the spec wrote, so the
    /// duck-and-hold sequence can be exercised without a pack on disk.
    func _test_play(url: URL, onFinished: (() -> Void)? = nil) {
        startPlayback(url: url, onFinished: onFinished)
    }
    #endif
}
