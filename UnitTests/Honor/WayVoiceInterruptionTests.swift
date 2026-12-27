import XCTest
import AVFoundation
import Combine
@testable import Pilgrim

/// A phone call, and what comes back after it: the Way voice, the guide
/// prompt and the whisper, each over a real silent file. Every player is
/// driven through its own handler, as the coordinator does on the main queue.
final class WayVoiceInterruptionTests: XCTestCase {

    private var voice: WayVoicePlayer { .shared }
    private var guide: VoiceGuidePlayer { .shared }
    private var whispers: AudioPriorityQueue { .shared }

    override func setUp() {
        super.setUp()
        reset()
    }

    override func tearDown() {
        reset()
        super.tearDown()
    }

    private func reset() {
        for player in [voice.handleInterruption, guide.handleInterruption, whispers.handleInterruption] {
            player(.ended(shouldResume: false))
        }
        guide.stop()
        voice.onFinished = nil
        voice.stop()
        whispers.stopWhisper()
        settleCombineSchedulers()
    }

    private func audioFile(duration: TimeInterval = 5) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("call-\(UUID().uuidString).wav")
        try TestAudioFile.writeSilentAudioFile(to: url, duration: duration)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// A handler set of any subset, in any order: the coordinator keeps its
    /// observers in a dictionary and promises none.
    private func call(_ players: [(AudioSessionCoordinator.InterruptionEvent) -> Void], resumes: Bool = true) {
        for player in players { player(.began) }
        settleCombineSchedulers()
        for player in players { player(.ended(shouldResume: resumes)) }
        settleCombineSchedulers()
    }

    // MARK: - The Way voice

    func testAVoiceComesBackAfterACall() throws {
        voice.play(url: try audioFile(), volume: 0.8)

        voice.handleInterruption(.began)
        XCTAssertFalse(voice._test_isSounding)
        XCTAssertTrue(voice.isPlayingWayVoice, "a whisper must keep waiting for it")

        voice.handleInterruption(.ended(shouldResume: true))
        XCTAssertTrue(voice._test_isSounding)
    }

    func testAVoiceTheWalkerPausedStaysPausedAfterACall() throws {
        voice.play(url: try audioFile(), volume: 0.8)
        voice.pause()

        call([voice.handleInterruption])

        XCTAssertFalse(voice._test_isSounding)
        XCTAssertTrue(voice.isPlayingWayVoice)
    }

    func testAVoicePausedDuringACallStaysPausedAfterIt() throws {
        voice.play(url: try audioFile(), volume: 0.8)
        voice.handleInterruption(.began)
        voice.pause()

        voice.handleInterruption(.ended(shouldResume: true))

        XCTAssertFalse(voice._test_isSounding)
    }

    /// The hint not to resume is for an app that takes the audio over. A
    /// voice mixes with whatever plays now, and silence would last all walk.
    func testAVoiceComesBackWhateverTheSystemAdvises() throws {
        voice.play(url: try audioFile(), volume: 0.8)

        call([voice.handleInterruption], resumes: false)

        XCTAssertTrue(voice._test_isSounding)
    }

    func testAVoiceReachedDuringACallWaitsForItsEnd() throws {
        var finishes = 0
        voice.onFinished = { finishes += 1 }
        voice.handleInterruption(.began)

        voice.play(url: try audioFile(), volume: 0.8)
        XCTAssertFalse(voice._test_isSounding)

        voice.handleInterruption(.ended(shouldResume: true))
        XCTAssertTrue(voice._test_isSounding)
        XCTAssertEqual(finishes, 0)
    }

    // MARK: - The guide

    func testAPromptComesBackAfterACall() throws {
        var finishes = 0
        guide._test_play(url: try audioFile(), onFinished: { finishes += 1 })

        guide.handleInterruption(.began)
        XCTAssertFalse(guide._test_isSounding)
        XCTAssertTrue(guide.isPlaying, "a voice waiting for the prompt must keep waiting")

        guide.handleInterruption(.ended(shouldResume: true))
        XCTAssertTrue(guide._test_isSounding)
        XCTAssertEqual(finishes, 0)
    }

    func testAPromptComesBackWhateverTheSystemAdvises() throws {
        guide._test_play(url: try audioFile())

        call([guide.handleInterruption], resumes: false)

        XCTAssertTrue(guide._test_isSounding)
    }

    func testAPromptDueDuringACallWaitsForItsEnd() throws {
        guide.handleInterruption(.began)
        guide._test_play(url: try audioFile())
        XCTAssertFalse(guide._test_isSounding)

        guide.handleInterruption(.ended(shouldResume: true))
        XCTAssertTrue(guide._test_isSounding)
    }

    /// Whichever hears the call end first, the voice waits for the prompt.
    func testAVoiceHeldByAPromptStaysBehindItAfterACall() throws {
        for order in [[voice.handleInterruption, guide.handleInterruption],
                      [guide.handleInterruption, voice.handleInterruption]] {
            voice.play(url: try audioFile(), volume: 0.8)
            guide._test_play(url: try audioFile())

            call(order)
            XCTAssertTrue(guide._test_isSounding)
            XCTAssertFalse(voice._test_isSounding)

            guide.stop()
            settleCombineSchedulers()
            XCTAssertTrue(voice._test_isSounding, "the prompt's end hands the voice back")
            voice.stop()
        }
    }

    // MARK: - Whispers

    func testAWhisperComesBackAfterACall() throws {
        whispers.playWhisper(url: try audioFile())

        whispers.handleInterruption(.began)
        XCTAssertFalse(whispers._test_isSounding)

        whispers.handleInterruption(.ended(shouldResume: true))
        XCTAssertTrue(whispers._test_isSounding)
    }

    func testAWhisperComesBackWhateverTheSystemAdvises() throws {
        whispers.playWhisper(url: try audioFile())

        call([whispers.handleInterruption], resumes: false)

        XCTAssertTrue(whispers._test_isSounding)
    }

    func testAWhisperMetDuringACallWaitsForItsEnd() throws {
        whispers.handleInterruption(.began)
        whispers.playWhisper(url: try audioFile())
        XCTAssertFalse(whispers.isPlayingWhisper)

        whispers.handleInterruption(.ended(shouldResume: true))
        settleCombineSchedulers()
        XCTAssertTrue(whispers._test_isSounding)
    }

    func testTheVoiceGoesBeforeAWhisperMetDuringTheSameCall() throws {
        for player in [whispers.handleInterruption, voice.handleInterruption] { player(.began) }
        let whisper = try audioFile()
        voice.play(url: try audioFile(), volume: 0.8)
        whispers.playWhisper(url: whisper)

        for player in [whispers.handleInterruption, voice.handleInterruption] { player(.ended(shouldResume: true)) }
        settleCombineSchedulers()

        XCTAssertTrue(voice._test_isSounding)
        XCTAssertEqual(whispers._test_pendingWhisperURL, whisper, "still waiting, not cut")
    }

    // MARK: - Wiring

    func testEachPlayerHearsTheCoordinator() throws {
        let coordinator = AudioSessionCoordinator.shared
        let voice = WayVoicePlayer()
        defer { voice.stop() }
        _ = whispers
        voice.play(url: try audioFile(), volume: 0.8)

        coordinator._test_simulateInterruptionBegan()
        settleCombineSchedulers()
        XCTAssertFalse(voice._test_isSounding)
        coordinator._test_simulateInterruptionEnded(shouldResume: true)
        settleCombineSchedulers()
        XCTAssertTrue(voice._test_isSounding)
        voice.stop()

        guide._test_play(url: try audioFile())
        coordinator._test_simulateInterruptionBegan()
        settleCombineSchedulers()
        XCTAssertFalse(guide._test_isSounding)
        coordinator._test_simulateInterruptionEnded(shouldResume: true)
        settleCombineSchedulers()
        XCTAssertTrue(guide._test_isSounding)
        guide.stop()
        settleCombineSchedulers()

        whispers.playWhisper(url: try audioFile())
        coordinator._test_simulateInterruptionBegan()
        settleCombineSchedulers()
        XCTAssertFalse(whispers._test_isSounding)
        coordinator._test_simulateInterruptionEnded(shouldResume: true)
        settleCombineSchedulers()
        XCTAssertTrue(whispers._test_isSounding)
    }
}
