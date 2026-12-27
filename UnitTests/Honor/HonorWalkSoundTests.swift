import XCTest
import Combine
import CoreLocation
@testable import Pilgrim

/// What a walker hears on an honor walk, through the real players: which
/// voice sounds while a gate is closed, and what is left when the walk ends.
final class HonorWalkSoundTests: XCTestCase {

    private final class StillHeading: HeadingProviding {
        var headingPublisher: AnyPublisher<Double?, Never> { Empty().eraseToAnyPublisher() }
        func start() {}
        func stop() {}
    }

    private var vm: ActiveWalkViewModel!
    private var recordingURL: URL!
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private var voice: WayVoicePlayer { .shared }
    private var guide: VoiceGuidePlayer { .shared }
    private var whispers: AudioPriorityQueue { .shared }

    override func setUpWithError() throws {
        try super.setUpWithError()
        UserPreferences.honorVoicesEnabled.value = true
        UserPreferences.soundsEnabled.value = true
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        recordingURL = docs.appendingPathComponent("Recordings/honor-sound-test.wav")
        try FileManager.default.createDirectory(at: recordingURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try TestAudioFile.writeSilentAudioFile(to: recordingURL, duration: 20)
        silence()
        vm = makeVM()
    }

    override func tearDown() {
        vm.cancel()
        vm = nil
        silence()
        try? FileManager.default.removeItem(at: recordingURL)
        UserPreferences.honorVoicesEnabled.delete()
        UserPreferences.soundsEnabled.delete()
        super.tearDown()
    }

    private func silence() {
        guide.stop()
        voice.onFinished = nil
        voice.stop()
        voice.setRate(1)
        whispers.stopWhisper()
        SoundscapePlayer.shared.stop(fadeDuration: 0)
        settleCombineSchedulers()
    }

    /// A straight kilometre with one voice, 300 m along.
    private func makeVM() -> ActiveWalkViewModel {
        let route = (0...10).map { i in WayPoint(lat: 0, lon: Double(i) * 0.000898, alt: nil, t: Double(i) * 60) }
        let spoken = WayMoment(id: "voice-1", frac: 0.3, at: WayCoordinate(lat: 0, lon: 300 / 111_320),
                               kind: .voice(endFrac: 0.35, duration: 20, kind: .spoken,
                                            media: .recording(relativePath: "Recordings/honor-sound-test.wav")))
        let way = Way(id: "walk:sound", source: .ownWalk(UUID()), title: "Sound way", departedAt: start, tzIdentifier: nil,
                      expires: nil, route: route, totalDistanceMeters: 1000, theirActiveSeconds: 600,
                      moments: [spoken], weather: nil)
        var senses = HonorSenses()
        senses.makeHeadingProvider = { StillHeading() }
        senses.isAppActive = { false }
        let vm = ActiveWalkViewModel(mode: .honor, way: way, honorSenses: senses)
        settleCombineSchedulers()
        return vm
    }

    private func begin() {
        vm.builder.setStatus(.ready)
        vm.startRecording()
        settleCombineSchedulers()
    }

    private func walk(to meters: Double) {
        vm.currentLocation = TempRouteDataSample(
            uuid: nil, timestamp: start.addingTimeInterval(meters), latitude: 0, longitude: meters / 111_320,
            altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, speed: 1.4, direction: 90)
        settleCombineSchedulers()
    }

    private func beginAndReachTheVoice() throws -> WayMoment {
        begin()
        walk(to: 0)
        walk(to: 300)
        return try XCTUnwrap(vm.activeVoice)
    }

    private func sit() {
        vm.startMeditation()
        settleCombineSchedulers()
    }

    private func stand() {
        vm.endMeditationSilently()
        settleCombineSchedulers()
    }

    private func audioFile(duration: TimeInterval = 20) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sound-\(UUID().uuidString).wav")
        try TestAudioFile.writeSilentAudioFile(to: url, duration: duration)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    // MARK: - Gates (#101)

    func testAVoiceTheWalkerPausedStaysPausedAfterASitting() throws {
        let spoken = try beginAndReachTheVoice()
        vm.togglePlayback(of: spoken)

        sit()
        stand()

        XCTAssertFalse(voice._test_isSounding)
        XCTAssertTrue(vm.isVoicePaused, "the chip still offers to play it")
        vm.togglePlayback(of: spoken)
        XCTAssertTrue(voice._test_isSounding)
    }

    func testAVoiceWaitingBehindAPromptNeverStartsInASitting() throws {
        begin()
        walk(to: 0)
        guide._test_play(url: try audioFile())
        walk(to: 300)
        XCTAssertFalse(voice._test_isSounding, "precondition: it waits for the prompt")

        sit()
        guide.stop()
        settleCombineSchedulers()
        XCTAssertFalse(voice._test_isSounding)

        stand()
        XCTAssertTrue(voice._test_isSounding)
    }

    func testAReplyIsPausedByASittingAndComesBack() throws {
        begin()
        walk(to: 0)
        vm.playReply(url: try audioFile())
        XCTAssertTrue(voice._test_isSounding)

        sit()
        XCTAssertFalse(voice._test_isSounding)

        stand()
        XCTAssertTrue(voice._test_isSounding)
    }

    func testAReplayedVoiceIsPausedByARecording() throws {
        let spoken = try beginAndReachTheVoice()
        vm.skipVoice()
        vm.togglePlayback(of: spoken)
        XCTAssertTrue(voice._test_isSounding)

        vm.isRecordingVoice = true
        settleCombineSchedulers()
        XCTAssertFalse(voice._test_isSounding)
        XCTAssertTrue(vm.isVoicePaused)

        vm.isRecordingVoice = false
        settleCombineSchedulers()
        XCTAssertTrue(voice._test_isSounding)
        XCTAssertFalse(vm.isVoicePaused)
    }

    // MARK: - A call (#102)

    func testAVoiceComesBackAfterACallInItsPlace() throws {
        _ = try beginAndReachTheVoice()
        let coordinator = AudioSessionCoordinator.shared

        coordinator._test_simulateInterruptionBegan()
        settle(turns: 3)
        XCTAssertFalse(voice._test_isSounding)
        XCTAssertTrue(vm.isVoicePaused)

        coordinator._test_simulateInterruptionEnded(shouldResume: true)
        settle(turns: 3)
        XCTAssertTrue(voice._test_isSounding)
        XCTAssertFalse(vm.isVoicePaused)
    }

    /// Twenty minutes on the phone is a mile of walking. The voices passed on
    /// the way stay behind, as they do when passed while recording.
    func testAVoiceLeftFarBehindDuringACallStaysBehind() throws {
        begin()
        walk(to: 0)
        let coordinator = AudioSessionCoordinator.shared
        coordinator._test_simulateInterruptionBegan()
        settle(turns: 3)
        for meters in stride(from: 100.0, through: 900, by: 100) { walk(to: meters) }

        coordinator._test_simulateInterruptionEnded(shouldResume: true)
        settle(turns: 3)

        XCTAssertFalse(voice._test_isSounding)
        XCTAssertNil(vm.activeVoice)
    }

    private func settle(turns: Int) {
        for _ in 0..<turns { settleCombineSchedulers() }
    }

    // MARK: - Rate (#105)

    func testEachWalkStartsAtTheRateItsButtonReads() throws {
        voice.setRate(2)

        begin()

        XCTAssertEqual(vm.voiceRate, 1)
        XCTAssertEqual(voice.playbackRate, 1)
    }

    // MARK: - The walk's end (#103)

    func testAWaitingWhisperIsDroppedWhenTheWalkEnds() throws {
        for end in [vm.stop, vm.cancel] {
            guide._test_play(url: try audioFile())
            whispers.playWhisper(url: try audioFile())
            XCTAssertNotNil(whispers._test_pendingWhisperURL, "precondition: it waits for the prompt")

            end()
            settleCombineSchedulers()

            XCTAssertNil(whispers._test_pendingWhisperURL)
            XCTAssertFalse(whispers.isPlayingWhisper)
        }
    }

    func testASoundingWhisperStopsWhenTheWalkEnds() throws {
        whispers.playWhisper(url: try audioFile())

        vm.stop()
        settleCombineSchedulers()

        XCTAssertFalse(whispers.isPlayingWhisper)
    }

    /// The prompt hands the soundscape its level back. That has to land
    /// before the fade starts, not on top of it.
    func testTheSoundscapeFadesOutThoughAPromptIsSpeaking() throws {
        let asset = AudioAsset(id: "walk-end-fade", type: .soundscape, name: "f", displayName: "f", durationSec: 30,
                               r2Key: "soundscape/walk-end-fade.aac", fileSizeBytes: 1, usageTags: [])
        let file = AudioFileStore.shared.destinationURL(for: asset)
        try TestAudioFile.writeSilentAudioFile(to: file, duration: 30)
        defer { try? FileManager.default.removeItem(at: file) }
        SoundscapePlayer.shared.play(asset, volume: 0.9, fadeDuration: 0)
        guide._test_play(url: try audioFile())
        let soundscape = try XCTUnwrap(SoundscapePlayer.shared._test_activePlayer)

        vm.stop()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))

        XCTAssertLessThan(soundscape.volume, 0.5)
    }
}
