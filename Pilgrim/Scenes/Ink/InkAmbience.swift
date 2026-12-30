import AVFoundation

/// The quiet sound of the land. Its clock and its one player are there only while the land moves, and for two seconds after.
@MainActor
final class InkAmbience {
    private static let name = "inkLand"
    private(set) var mixer = InkMixer()
    private(set) var player: AVAudioPlayer?
    private(set) var clock: InkRide?
    private var playing: InkSounds?, last = 0.0, lastMove = 0.0, wanted = InkSounds.forest, drop: AVAudioPlayer?
    /// Whether somebody is being heard, who should not have to speak up.
    var isSomeoneSpeaking: () -> Bool = { false }
    var isAllowed: () -> Bool = { InkQuiet.isAllowed }
    /// Where a sound lies, nil while the phone does not have it.
    var file: (InkSounds) -> URL? = { sound in
        AudioManifestService.shared.asset(byId: sound.rawValue).flatMap { AudioFileStore.shared.localURL(for: $0) }
    }

    private var usual: Double { UserPreferences.soundscapeVolume.value * InkSounds.loudness }

    /// The land has moved, and somebody is here now.
    func moved(to sound: @autoclosure () -> InkSounds) {
        let now = CACurrentMediaTime()
        lastMove = now
        guard clock == nil || now - last > 0.05 else { return }
        // Where nothing may sound, nothing is looked up and no clock runs.
        guard clock != nil || isAllowed() else { return }
        wanted = sound()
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
        guard !mixer.isOver || drop?.isPlaying == true else { return stop() }
        if mixer.current != playing { play(mixer.current) }
        player?.volume = Float(mixer.loudness * usual * (isSomeoneSpeaking() ? 0.45 : 1))
    }

    private func play(_ sound: InkSounds?) {
        player?.stop()
        player = nil
        playing = sound
        guard let sound, let file = file(sound) else { return }
        AudioSessionCoordinator.shared.activate(for: .ambient, consumer: Self.name)
        do {
            let player = try AVAudioPlayer(contentsOf: file)
            (player.volume, player.numberOfLoops) = (0, -1)
            // Not always the same first seconds.
            player.currentTime = .random(in: 0..<max(1, player.duration * 0.8))
            player.play()
            self.player = player
        } catch {
            print("[InkAmbience] Could not play \(sound.rawValue): \(error)")
        }
    }

    /// One drop into the water that answers.
    func drip(_ number: Int) {
        guard isAllowed() else { return }
        AudioSessionCoordinator.shared.activate(for: .ambient, consumer: Self.name)
        drop?.stop()
        drop = try? AVAudioPlayer(data: InkDrop.file(number), fileTypeHint: AVFileType.wav.rawValue)
        drop?.volume = Float(usual * 0.9)
        drop?.play()
        // It puts everything away when the drop has fallen.
        start()
    }

    func stop() {
        clock?.stop()
        clock = nil
        player?.stop()
        drop?.stop()
        (player, drop, playing, mixer) = (nil, nil, nil, InkMixer())
        AudioSessionCoordinator.shared.deactivate(consumer: Self.name)
    }
}
