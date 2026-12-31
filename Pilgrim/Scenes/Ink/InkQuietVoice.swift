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
    private let sound = InkPlayer("inkVoice")
    var isSpeaking: Bool { sound.isOn }

    func say(_ path: String) {
        stop()
        guard let file = InkQuiet.file(path) else { return }
        sound.start({ try AVAudioPlayer(contentsOf: file) }, then: { $0.setVolume(Self.loudness, fadeDuration: 0.6) })
    }

    /// Whoever fades it also stops it.
    func fade(for seconds: Double) { sound.player?.setVolume(0, fadeDuration: seconds) }

    func stop() { sound.stop() }
}
