import AVFoundation

/// The quiet sound of the land. Its clock and its one player are there only while the land moves, and for two seconds after.
@MainActor
final class InkAmbience {
    private(set) var mixer = InkMixer()
    private let sound = InkPlayer("inkLand"), drop = InkPlayer("inkDrop")
    var player: AVAudioPlayer? { sound.player }
    private(set) var clock: InkRide?
    private var playing: InkSounds?, last = 0.0, lastMove = 0.0, wanted = InkSounds.forest, dropped = 0.0
    /// Whether somebody is being heard, who should not have to speak up.
    var isSomeoneSpeaking: () -> Bool = { false }
    var isAllowed: () -> Bool = { InkQuiet.isAllowed }
    /// Where a sound lies, nil while the phone does not have it.
    var file: (InkSounds) -> URL? = { sound in
        AudioManifestService.shared.asset(byId: sound.rawValue).flatMap { AudioFileStore.shared.localURL(for: $0) }
    }

    private var usual: Double { UserPreferences.soundscapeVolume.value * InkSounds.loudness }

    /// The land has moved, and somebody is here now.
    func moved(to here: @autoclosure () -> InkSounds) {
        let now = CACurrentMediaTime()
        lastMove = now
        guard clock == nil || now - last > 0.05 else { return }
        // Where nothing may sound, nothing is looked up and no clock runs.
        guard clock != nil || isAllowed() else { return }
        wanted = here()
        start()
    }

    private func start() {
        guard clock == nil else { return }
        last = CACurrentMediaTime()
        clock = InkRide(for: .infinity, rate: 10, of: self) { [weak self] _ in self?.pass() }
    }

    private func pass() {
        let now = CACurrentMediaTime(), seconds = min(0.3, now - last)
        last = now
        guard isAllowed() else { return stop() }
        mixer.pass(seconds, isMoving: now - lastMove < 0.25, wanted: wanted)
        guard !mixer.isOver || now - dropped < 1.1 else { return stop() }
        if mixer.current != playing { play(mixer.current) }
        player?.volume = Float(mixer.loudness * usual * (isSomeoneSpeaking() ? 0.45 : 1))
    }

    private func play(_ next: InkSounds?) {
        playing = next
        guard let next, let file = file(next) else { return sound.stop() }
        sound.start {
            let player = try AVAudioPlayer(contentsOf: file)
            player.numberOfLoops = -1
            // Not always the same first seconds.
            player.currentTime = .random(in: 0..<max(1, player.duration * 0.8))
            return player
        }
    }

    /// One drop into the water that answers.
    func drip(_ number: Int) {
        guard isAllowed() else { return }
        let loudness = Float(usual * 0.9)
        dropped = CACurrentMediaTime()
        drop.start({ try AVAudioPlayer(data: InkDrop.file(number), fileTypeHint: AVFileType.wav.rawValue) }, then: { $0.volume = loudness })
        // It puts everything away when the drop has fallen.
        start()
    }

    func stop() {
        clock?.stop()
        clock = nil
        sound.stop()
        drop.stop()
        (playing, mixer) = (nil, InkMixer())
    }
}
