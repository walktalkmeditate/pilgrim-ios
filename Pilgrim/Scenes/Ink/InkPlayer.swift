import AVFoundation

/// One sound of the land. The audio session and the file may each take a moment, and a scroll must not wait for them, so
/// all of that happens one after the other on a queue of its own.
@MainActor
final class InkPlayer {
    private static let queue = DispatchQueue(label: "org.walktalkmeditate.pilgrim.ink.sound", qos: .userInitiated)
    private let name: String
    private var number = 0
    private(set) var player: AVAudioPlayer?
    /// Wanted, although it may not be there yet.
    private(set) var isOn = false

    init(_ name: String) { self.name = name }

    /// Begins silent. `make` runs away from the main thread.
    func start(_ make: @escaping @Sendable () throws -> AVAudioPlayer?, then ready: @escaping (AVAudioPlayer) -> Void = { _ in }) {
        number += 1
        let mine = number, name = name, old = player
        (player, isOn) = (nil, true)
        Self.queue.async {
            old?.stop()
            AudioSessionCoordinator.shared.activate(for: .ambient, consumer: name)
            var made: AVAudioPlayer?
            do {
                made = try make()
            } catch {
                print("[InkPlayer] Could not play \(name): \(error)")
            }
            made?.volume = 0
            if made?.play() != true { made = nil }
            DispatchQueue.main.async { [weak self] in
                // Somebody else began, or it was stopped in the meantime.
                guard let self, number == mine, let made else {
                    Self.queue.async { made?.stop() }
                    return
                }
                player = made
                ready(made)
            }
        }
    }

    func stop() {
        guard isOn else { return }
        number += 1
        let old = player, name = name
        (player, isOn) = (nil, false)
        Self.queue.async {
            old?.stop()
            AudioSessionCoordinator.shared.deactivate(consumer: name)
        }
    }
}
