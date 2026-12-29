import Combine
import Foundation

/// Everything that was said on one walk, played one recording after another.
@MainActor
final class InkVoices: ObservableObject {
    @Published private(set) var isPlaying = false
    let minutes: TimeInterval
    /// The beginning of what was said, once it was written down.
    let words: String?

    private let paths: [String]
    private let player = AudioPlayerModel()
    private var next = 0
    private var listening: AnyCancellable?

    init(_ recordings: [(path: String, seconds: TimeInterval, words: String?)]) {
        let heard = recordings.filter { !$0.path.isEmpty }
        paths = heard.map(\.path)
        minutes = heard.reduce(0) { $0 + $1.seconds }
        words = recordings.lazy.compactMap(\.words).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }.map(Self.beginning)
        // The player says that a recording is over by having none.
        listening = player.$currentPath.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.goOn() }
        }
    }

    var isEmpty: Bool { paths.isEmpty }

    private func goOn() {
        guard isPlaying, player.currentPath == nil else { return }
        playNext()
    }

    func toggle() {
        if isPlaying {
            isPlaying = false
            player.pause()
        } else if player.currentPath != nil {
            isPlaying = true
            player.resume()
        } else {
            next = 0
            isPlaying = true
            playNext()
        }
    }

    func stop() {
        isPlaying = false
        player.stop()
    }

    private func playNext() {
        guard next < paths.count else {
            isPlaying = false
            return
        }
        next += 1
        player.play(relativePath: paths[next - 1])
        // Its file may be gone.
        if player.currentPath == nil { playNext() }
    }

    /// Enough to remember it by, and never half a word.
    static func beginning(of text: String) -> String {
        let most = 160
        guard text.count > most else { return text }
        let cut = text.prefix(most), end = cut.lastIndex { $0.isWhitespace } ?? cut.endIndex
        return cut[..<end].trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) + "…"
    }
}
