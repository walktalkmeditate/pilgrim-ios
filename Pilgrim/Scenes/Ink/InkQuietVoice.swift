import AVFoundation

/// Whether the land may make a sound of its own accord just now.
@MainActor
enum InkQuiet {
    static var isAllowed: Bool {
        UserPreferences.soundsEnabled.value && !AudioSessionCoordinator.shared.onCall.value
            && !AudioSessionCoordinator.shared.interrupted.value && !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
    }

    static func file(_ path: String) -> URL? {
        guard !path.isEmpty, let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let file = folder.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }
}

/// One recording at a time, half as loud as on its own page, and silent when the phone is.
@MainActor
final class InkQuietVoice {
    static let loudness: Float = 0.5
    private static let name = "inkVoice"
    private(set) var player: AVAudioPlayer?

    func say(_ path: String) {
        stop()
        guard let file = InkQuiet.file(path) else { return }
        AudioSessionCoordinator.shared.activate(for: .ambient, consumer: Self.name)
        do {
            let player = try AVAudioPlayer(contentsOf: file)
            player.volume = 0
            guard player.play() else { return stop() }
            player.setVolume(Self.loudness, fadeDuration: 0.6)
            self.player = player
        } catch {
            print("[InkQuietVoice] Could not play: \(error)")
            stop()
        }
    }

    /// Whoever fades it also stops it.
    func fade(for seconds: Double) { player?.setVolume(0, fadeDuration: seconds) }

    func stop() {
        player?.stop()
        player = nil
        AudioSessionCoordinator.shared.deactivate(consumer: Self.name)
    }
}
