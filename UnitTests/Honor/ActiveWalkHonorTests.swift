import XCTest
import Combine
import CoreLocation
@testable import Pilgrim

final class ActiveWalkHonorTests: XCTestCase {

    private final class SpyVoicePlayer: WayVoicePlaying {
        var onFinished: (() -> Void)?
        var played: [URL] = []
        var pauses = 0, resumes = 0, stops = 0
        var seeks: [Double] = []
        var rates: [Float] = []
        func play(url: URL, volume: Float) { played.append(url) }
        func pause() { pauses += 1 }
        func resume() { resumes += 1 }
        func stop() { stops += 1 }
        func seek(toFraction fraction: Double) { seeks.append(fraction) }
        func setRate(_ rate: Float) { rates.append(rate) }
    }

    private final class SpyHeading: HeadingProviding {
        let subject = CurrentValueSubject<Double?, Never>(nil)
        var starts = 0, stops = 0
        var headingPublisher: AnyPublisher<Double?, Never> { subject.eraseToAnyPublisher() }
        func start() { starts += 1 }
        func stop() { stops += 1 }
    }

    private var player: SpyVoicePlayer!
    private var heading: SpyHeading!
    var vm: ActiveWalkViewModel!
    private var recordingURL: URL!
    let start = Date(timeIntervalSince1970: 1_000_000)

    private func way(id: String = "walk:test") -> Way {
        let route = (0...10).map { i in WayPoint(lat: 0, lon: Double(i) * 0.000898, alt: nil, t: Double(i) * 60) }
        let voice = WayMoment(id: "voice-1", frac: 0.3, at: WayCoordinate(lat: 0, lon: 300 / 111_320),
                              kind: .voice(endFrac: 0.35, duration: 20, kind: .spoken, media: .recording(relativePath: "Recordings/honor-test.m4a")))
        let sit = WayMoment(id: "sit-1", frac: 0.5, at: WayCoordinate(lat: 0, lon: 500 / 111_320),
                            kind: .meditation(minutes: 7, isEstimate: false))
        return Way(id: id, source: .ownWalk(UUID()), title: "Test way", departedAt: start, tzIdentifier: nil,
                   expires: nil, route: route, totalDistanceMeters: 1000, theirActiveSeconds: 600,
                   moments: [voice, sit], weather: nil)
    }

    private func makeVM() -> ActiveWalkViewModel {
        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.makeHeadingProvider = { [heading] in heading! }
        senses.isAppActive = { false }
        let vm = ActiveWalkViewModel(mode: .honor, way: way(), honorSenses: senses)
        settleCombineSchedulers()
        return vm
    }

    override func setUpWithError() throws {
        // The engine only queues voices when both the honor toggle and the
        // master Sounds switch are on; a sibling suite may have left either
        // off in the shared defaults.
        UserPreferences.honorVoicesEnabled.value = true
        UserPreferences.soundsEnabled.value = true
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        recordingURL = docs.appendingPathComponent("Recordings/honor-test.m4a")
        try FileManager.default.createDirectory(at: recordingURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        _ = try TestAudioFile.writeSilentAudioFile(to: recordingURL)
        player = SpyVoicePlayer()
        heading = SpyHeading()
        vm = makeVM()
    }

    override func tearDown() {
        vm.cancel()
        vm = nil
        try? FileManager.default.removeItem(at: recordingURL)
        UserPreferences.honorVoicesEnabled.delete()
        UserPreferences.honorSoftTapEnabled.delete()
        UserPreferences.soundsEnabled.delete()
        super.tearDown()
    }

    func fix(lon: Double, seconds: Double) -> TempRouteDataSample {
        TempRouteDataSample(uuid: nil, timestamp: start.addingTimeInterval(seconds), latitude: 0, longitude: lon,
                            altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, speed: 1.4, direction: 90)
    }

    /// Every engine stream hops through `receive(on: .main)`: settle after each write.
    func drive(_ sample: TempRouteDataSample) {
        vm.currentLocation = sample
        settleCombineSchedulers()
    }

    /// The builder refuses `.recording` straight from `.waiting`; in the app
    /// the components report readiness first, and on the simulator none ever
    /// does. Without the real `.recording` status the engine's pause gate
    /// would stay shut and no voice could start.
    func begin(startedSecondsAgo: TimeInterval = 0) {
        vm.builder.setStatus(.ready)
        if startedSecondsAgo > 0 {
            vm.builder._test_setStartDate(Date().addingTimeInterval(-startedSecondsAgo))
        }
        vm.startRecording()
        settleCombineSchedulers()
    }

    private func recordedEvents() throws -> [TempWalkEvent] {
        try awaitPublisher(vm.builder.workoutEventsPublisher)
    }

    func testEngineBootsOnRecordingStartAndWritesTheMarkerEvent() throws {
        begin()
        XCTAssertNotNil(vm.honorEngine)
        XCTAssertTrue(try recordedEvents().contains { $0.eventType == .honorMode })
    }

    func testVoicePlaysWhereItWasSpokenAndSitOffersACard() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertEqual(player.played, [recordingURL])
        XCTAssertEqual(vm.activeVoice?.id, "voice-1")
        XCTAssertEqual(vm.heardVoiceIDs, ["voice-1"])
        XCTAssertEqual(vm.honorCards.map(\.id), ["voice-1"], "a starting voice raises its own card")
        drive(fix(lon: 500 / 111_320, seconds: 400))
        XCTAssertEqual(vm.honorCards.map(\.id), ["voice-1", "sit-1"])
        vm.dismissTopCard()
        XCTAssertEqual(vm.honorCards.map(\.id), ["sit-1"])
        vm.dismissTopCard()
        XCTAssertTrue(vm.honorCards.isEmpty)
    }

    func testMeditationPausesTheVoiceAndResumesAfter() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        vm.startMeditation(SuggestedSitting(minutes: 7))
        settleCombineSchedulers()
        XCTAssertEqual(player.pauses, 1)
        XCTAssertTrue(vm.isVoicePaused)
        XCTAssertEqual(vm.suggestedSitting?.minutes, 7)
        vm.endMeditationSilently()
        settleCombineSchedulers()
        XCTAssertEqual(player.resumes, 1)
        XCTAssertFalse(vm.isVoicePaused)
        XCTAssertNil(vm.suggestedSitting)
    }

    func testTogglePlaybackAndSkip() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        let voice = vm.activeVoice!
        vm.togglePlayback(of: voice)
        XCTAssertEqual(player.pauses, 1)
        XCTAssertTrue(vm.isVoicePaused)
        vm.togglePlayback(of: voice)
        XCTAssertEqual(player.resumes, 1)
        vm.skipVoice()
        XCTAssertGreaterThanOrEqual(player.stops, 1)
        XCTAssertNil(vm.activeVoice)
    }

    func testTogglePlaybackBeforeTheEngineStartsMarksNothingHeard() {
        let voice = vm.way!.moments.first { $0.id == "voice-1" }!
        vm.togglePlayback(of: voice)
        XCTAssertTrue(vm.heardVoiceIDs.isEmpty)
        XCTAssertNil(vm.activeVoice)
    }

    func testMissingRecordingFileIsNeitherPlayedNorHeard() throws {
        try FileManager.default.removeItem(at: recordingURL)
        vm.cancel()
        vm = makeVM()
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertTrue(player.played.isEmpty)
        XCTAssertTrue(vm.heardVoiceIDs.isEmpty)
    }

    func testArrivalWritesEventWaypointAndTheCompanionDelta() throws {
        begin()
        drive(fix(lon: 0, seconds: 0))
        // Seeding the walk's own start date 500 s back, right AFTER the Way
        // anchors on that first on-Way fix, makes the one-second duration
        // timer agree with the engine's clock — the anchor lands at (near)
        // zero active duration, so `yourSeconds` below is a plain 500 s
        // delta and actually proves the companion delta gets measured.
        vm.builder._test_setStartDate(Date().addingTimeInterval(-500))
        vm.honorEngine?.updateActiveDuration(500)
        for i in 1...10 { drive(fix(lon: Double(i) * 0.000898, seconds: Double(i) * 60)) }
        for i in 0..<3 { drive(fix(lon: 10 * 0.000898, seconds: 700 + Double(i))) }
        XCTAssertTrue(try recordedEvents().contains { $0.eventType == .honorArrival })
        XCTAssertEqual(vm.waypoints.filter(HonorPersistence.isArrivalWaypoint).count, 1)
        XCTAssertEqual(vm.waypoints.first?.label, "Walked this way again: Test way")
        XCTAssertEqual(vm.honorArrival?.theirSeconds ?? 0, 600, accuracy: 1)
        XCTAssertEqual(vm.honorArrival?.yourSeconds ?? -1, 500, accuracy: 1)
    }

    func testStopTearsDownThePlayer() {
        begin()
        vm.stop()
        XCTAssertGreaterThanOrEqual(player.stops, 1)
        XCTAssertNil(vm.honorEngine)
    }

    func testNaturalFinishClearsTheVoiceAndAdvancesTheQueue() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertNotNil(vm.activeVoice)

        let onFinished = player.onFinished
        onFinished?()
        settleCombineSchedulers()
        XCTAssertNil(vm.activeVoice)
        XCTAssertFalse(vm.isVoicePaused)

        vm.stop()
        XCTAssertNil(vm.honorEngine)

        // Re-boot a live second engine on the same view model. `stop()` left
        // `mode`/`way` untouched and `honorEngine` nil, so the guard on
        // `startHonorEngineIfNeeded()` passes, and the builder goes back
        // to `.recording` (valid from `.ready`) so the new engine's
        // pause gate isn't shut before it can start a voice.
        vm.builder.setStatus(.recording)
        vm.startHonorEngineIfNeeded()
        settleCombineSchedulers()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertEqual(vm.activeVoice?.id, "voice-1")

        // The closure closed over the FIRST engine's honor generation;
        // firing it now that a second, live engine owns `activeVoice` must
        // be inert, not clear the second engine's voice.
        onFinished?()
        XCTAssertEqual(vm.activeVoice?.id, "voice-1")
        XCTAssertFalse(vm.isVoicePaused)
    }

    func testReplyHereMapsTheNextRecordingToTheOriginVoice() throws {
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WayStore(baseDirectory: storeDir)
        defer { try? FileManager.default.removeItem(at: storeDir) }
        let testWay = way(id: "walk:\(UUID().uuidString)")
        try store.save(testWay)

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        senses.store = { store }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        let voice = testWay.moments.first { $0.id == "voice-1" }!

        // Before the walk starts, `VoiceRecordingManagement.startRecording()`
        // bails on its own `isWalkActive` guard regardless of the test
        // host's microphone authorization — a deterministic way to drive
        // the "never opens" path without depending on that authorization
        // state (this test host, unlike the brief's assumption, does grant
        // the recorder real mic access once a walk is active — see below).
        vm.replyHere(to: voice)
        XCTAssertFalse(vm.voiceRecordingManagement.isRecording)
        XCTAssertNil(vm.pendingReplyOrigin)

        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertEqual(vm.activeVoice?.id, "voice-1")

        // Unlike the pre-walk attempt above, the recorder really does open
        // now that the walk is active in this test host.
        vm.replyHere(to: voice)
        XCTAssertNotNil(vm.pendingReplyOrigin)
        if vm.voiceRecordingManagement.isRecording {
            vm.toggleVoiceRecording()
            settleCombineSchedulers()
        }

        // This test host's recorder does open successfully once the walk is
        // active, so exercising the mapping through a real record → stop →
        // AVAudioRecorderDelegate → commit round trip would make this
        // test's timing depend on AVFoundation's asynchronous finish
        // callback. `recordReplyIfPending` — the exact call
        // `bindCompletedRecordings` makes once a real recording completes —
        // is called directly instead, keeping the test deterministic.
        vm.pendingReplyOrigin = vm.activeVoice
        let recording = TempVoiceRecording(uuid: UUID(), startDate: start, endDate: start.addingTimeInterval(5),
                                           duration: 5, fileRelativePath: "Recordings/reply.m4a", isEnhanced: false)
        vm.recordReplyIfPending(latestRecording: recording)
        XCTAssertEqual(store.replies(for: testWay), [1: "Recordings/reply.m4a"])
        XCTAssertNil(vm.pendingReplyOrigin)
    }

    /// The same late delivery as the stage reflection, on a shared Way's
    /// voice: `stop()` must not take the origin or the subscription with it.
    func testAVoiceReplyStillRecordingWhenTheWalkEndsIsStillFiled() throws {
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WayStore(baseDirectory: storeDir)
        defer { try? FileManager.default.removeItem(at: storeDir) }
        let testWay = way(id: "walk:\(UUID().uuidString)")
        try store.save(testWay)

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        senses.store = { store }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        begin()
        let relativePath = "Recordings/late-voice-reply.m4a"
        vm.voiceRecordingManagement._test_setActiveRecording(start: start, relativePath: relativePath)
        settleCombineSchedulers()

        vm.replyHere(to: testWay.moments.first { $0.id == "voice-1" }!)
        XCTAssertEqual(vm.pendingReplyOrigin?.id, "voice-1")

        vm.stop()
        settleCombineSchedulers()
        vm.builder.flushVoiceRecordings([
            TempVoiceRecording(uuid: UUID(), startDate: start, endDate: start.addingTimeInterval(5),
                               duration: 5, fileRelativePath: relativePath, isEnhanced: false)
        ])
        settleCombineSchedulers()

        XCTAssertEqual(store.replies(for: testWay), [1: relativePath])
    }


    /// The walk's first recording was deleted since the last honoring, so the
    /// voice that was `voice-2` begins this walk as `voice-1`.
    func testAWalkFindsEachReplyUnderItsVoicesNewNumber() throws {
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WayStore(baseDirectory: storeDir)
        defer { try? FileManager.default.removeItem(at: storeDir) }
        let now = way(id: "walk:\(UUID().uuidString)")
        let voice = try XCTUnwrap(now.moments.first { $0.id == "voice-1" })
        let deleted = WayMoment(id: "voice-1", frac: 0.1, at: nil, kind: .voice(
            endFrac: 0.2, duration: 5, kind: .spoken, media: .recording(relativePath: "Recordings/deleted.m4a")))
        let before = WayMoment(id: "voice-2", frac: voice.frac, at: voice.at, kind: voice.kind)
        try store.save(Way(id: now.id, source: now.source, title: now.title, departedAt: now.departedAt, tzIdentifier: nil,
                           expires: nil, route: now.route, totalDistanceMeters: 1000, theirActiveSeconds: 600,
                           moments: [deleted, before], weather: nil))
        try store.setReply(wayId: now.id, originN: 2, relativePath: "Recordings/honor-test.m4a")

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        senses.store = { store }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: now, honorSenses: senses)
        settleCombineSchedulers()
        begin()

        XCTAssertEqual(vm.existingReplyURL(for: voice)?.lastPathComponent, "honor-test.m4a")
    }

    func testShowCardJumpsTheQueue() {
        let route = (0...10).map { i in WayPoint(lat: 0, lon: Double(i) * 0.000898, alt: nil, t: Double(i) * 60) }
        let first = WayMoment(id: "wp-1", frac: 0.2, at: WayCoordinate(lat: 0, lon: 200 / 111_320),
                              kind: .waypoint(label: "First", icon: "star"))
        let second = WayMoment(id: "wp-2", frac: 0.4, at: WayCoordinate(lat: 0, lon: 400 / 111_320),
                               kind: .waypoint(label: "Second", icon: "star"))
        let testWay = Way(id: "walk:test", source: .ownWalk(UUID()), title: "Two-card way", departedAt: start,
                          tzIdentifier: nil, expires: nil, route: route, totalDistanceMeters: 1000,
                          theirActiveSeconds: 600, moments: [first, second], weather: nil)
        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 200 / 111_320, seconds: 100))
        drive(fix(lon: 400 / 111_320, seconds: 200))

        XCTAssertEqual(vm.honorCards.map(\.id), ["wp-1", "wp-2"])
        vm.showCard(for: second)
        XCTAssertEqual(vm.honorCards.map(\.id), ["wp-2", "wp-1"])
    }

    func testArrivalCardCountsHeardVoicesAndReachedPlaces() throws {
        // A `.rest` moment sitting 1 km off the route the walker passes
        // `frac`-wise but never comes within the 60 m moment radius: it must
        // never fire `.momentReached`, so `placesPassed` must stay 1 (just
        // "sit-1"). `way.moments.count - voiceCount` would count it anyway
        // and give 2 — that's the bug this fixture is built to catch.
        let route = (0...10).map { i in WayPoint(lat: 0, lon: Double(i) * 0.000898, alt: nil, t: Double(i) * 60) }
        let voice = WayMoment(id: "voice-1", frac: 0.3, at: WayCoordinate(lat: 0, lon: 300 / 111_320),
                              kind: .voice(endFrac: 0.35, duration: 20, kind: .spoken, media: .recording(relativePath: "Recordings/honor-test.m4a")))
        let sit = WayMoment(id: "sit-1", frac: 0.5, at: WayCoordinate(lat: 0, lon: 500 / 111_320),
                            kind: .meditation(minutes: 7, isEstimate: false))
        let unreachedRest = WayMoment(id: "rest-1", frac: 0.7, at: WayCoordinate(lat: 0.009, lon: 700 / 111_320),
                                      kind: .rest(minutes: 3))
        let testWay = Way(id: "walk:test", source: .ownWalk(UUID()), title: "Test way", departedAt: start,
                          tzIdentifier: nil, expires: nil, route: route, totalDistanceMeters: 1000,
                          theirActiveSeconds: 600, moments: [voice, sit, unreachedRest], weather: nil)

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        begin(startedSecondsAgo: 500)
        vm.honorEngine?.updateActiveDuration(500)
        for i in 0...10 { drive(fix(lon: Double(i) * 0.000898, seconds: Double(i) * 60)) }
        for i in 0..<3 { drive(fix(lon: 10 * 0.000898, seconds: 700 + Double(i))) }
        XCTAssertEqual(vm.honorArrival?.voicesHeard, 1)
        XCTAssertEqual(vm.honorArrival?.placesPassed, 1)
    }

    func testExistingReplyURLResolvesFromTheStore() throws {
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WayStore(baseDirectory: storeDir)
        defer { try? FileManager.default.removeItem(at: storeDir) }
        let testWay = way(id: "walk:\(UUID().uuidString)")
        try store.save(testWay)

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        senses.store = { store }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        let voice = testWay.moments.first { $0.id == "voice-1" }!
        XCTAssertNil(vm.existingReplyURL(for: voice))

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let replyURL = docs.appendingPathComponent("Recordings/honor-reply.m4a")
        defer { try? FileManager.default.removeItem(at: replyURL) }
        try FileManager.default.createDirectory(at: replyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        _ = try TestAudioFile.writeSilentAudioFile(to: replyURL)
        try store.setReply(wayId: testWay.id, originN: 1, relativePath: "Recordings/honor-reply.m4a")

        XCTAssertEqual(vm.existingReplyURL(for: voice), replyURL.standardizedFileURL)

        // A mapping whose recording has since been deleted must read as no
        // reply at all, not as a URL with nothing behind it: the card would
        // otherwise offer "record again" over a reply that can't be played.
        try FileManager.default.removeItem(at: replyURL)
        XCTAssertNil(vm.existingReplyURL(for: voice))
    }

    func testSoftTapSetsTheCaption() {
        XCTAssertNil(vm.softTapCaption)
        vm.handleHonorEvent(.softTap(offWayMeters: 250))
        XCTAssertEqual(vm.softTapCaption, "off the way · \(WayDistance.string(meters: 250))")
    }

    func testDismissingTheArrivalCardKeepsTheDelta() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        // Seeded 500 s back right AFTER the first on-Way fix — see
        // testArrivalWritesEventWaypointAndTheCompanionDelta for why this
        // ordering is what makes `yourSeconds` below prove the delta.
        vm.builder._test_setStartDate(Date().addingTimeInterval(-500))
        vm.honorEngine?.updateActiveDuration(500)
        for i in 1...10 { drive(fix(lon: Double(i) * 0.000898, seconds: Double(i) * 60)) }
        for i in 0..<3 { drive(fix(lon: 10 * 0.000898, seconds: 700 + Double(i))) }
        XCTAssertNotNil(vm.honorArrival)

        // Tapping "continue" only retires the card. `MainCoordinatorView`
        // reads the companion delta off `honorArrival` at save time, so
        // clearing it here would lose the delta on every walk whose walker
        // dismisses the card before ending the walk.
        vm.honorArrivalCardDismissed = true
        XCTAssertTrue(vm.honorArrivalCardDismissed)
        XCTAssertEqual(vm.honorArrival?.theirSeconds ?? 0, 600, accuracy: 1)
        XCTAssertEqual(vm.honorArrival?.yourSeconds ?? -1, 500, accuracy: 1)
    }

    func testMediaURLForWayFileResolvesInsideTheStoreAndRejectsTraversal() throws {
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = WayStore(baseDirectory: storeDir)
        defer { try? FileManager.default.removeItem(at: storeDir) }
        let testWay = way(id: "walk:\(UUID().uuidString)")
        try store.save(testWay)

        var senses = HonorSenses()
        senses.makeVoicePlayer = { [player] in player! }
        senses.isAppActive = { false }
        senses.store = { store }
        vm.cancel()
        vm = ActiveWalkViewModel(mode: .honor, way: testWay, honorSenses: senses)
        settleCombineSchedulers()

        let mediaFile = store.mediaURL(for: testWay.id, relative: "audio/1.m4a")
        try FileManager.default.createDirectory(at: mediaFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        _ = try TestAudioFile.writeSilentAudioFile(to: mediaFile)

        // The traversal targets must actually exist on disk before the
        // assertions run: `resolvedMediaURL` returns nil both when the
        // containment check rejects a path AND when the (contained) file is
        // simply missing, so an escape target with nothing there would read
        // as "rejected" even if the containment check were deleted outright.
        // `.file("../../escape.m4a")` resolves to `mediaDirectory/../..` =
        // the store's own base directory.
        let escapedStoreFile = storeDir.appendingPathComponent("escape.m4a")
        XCTAssertTrue(FileManager.default.createFile(atPath: escapedStoreFile.path, contents: Data()))
        // `.recording(relativePath: "../Library/escape.m4a")` resolves to
        // Documents' sibling `Library/` — writable in the simulator, unlike
        // the container root a bare "../escape.m4a" would land in.
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let escapedLibraryFile = docs.deletingLastPathComponent().appendingPathComponent("Library/escape.m4a")
        try FileManager.default.createDirectory(at: escapedLibraryFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        XCTAssertTrue(FileManager.default.createFile(atPath: escapedLibraryFile.path, contents: Data()))
        defer {
            try? FileManager.default.removeItem(at: escapedStoreFile)
            try? FileManager.default.removeItem(at: escapedLibraryFile)
        }

        XCTAssertNotNil(vm.mediaURL(for: .file("audio/1.m4a")))
        XCTAssertNil(vm.mediaURL(for: .file("../../escape.m4a")))
        XCTAssertNil(vm.mediaURL(for: .recording(relativePath: "../Library/escape.m4a")))
    }
}

extension ActiveWalkHonorTests {

    func testDistanceToMomentReadsFromTheLastFix() {
        let voice = vm.way!.moments.first { $0.id == "voice-1" }!
        XCTAssertNil(vm.distanceToMoment(voice))
        begin()
        drive(fix(lon: 0, seconds: 0))
        XCTAssertEqual(vm.distanceToMoment(voice) ?? -1, 300, accuracy: 3)
        drive(fix(lon: 300 / 111_320, seconds: 200))
        XCTAssertEqual(vm.distanceToMoment(voice) ?? -1, 0, accuracy: 1)
    }

    func testAnUntouchedVoiceCardRetiresOnlyOnceItsVoiceHasEnded() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        let voice = vm.activeVoice!
        vm.showCard(for: voice)

        vm.retireIfUntouched(voice)
        XCTAssertTrue(vm.honorCards.contains(voice), "a card whose voice is still playing stays")

        player.onFinished?()
        vm.retireIfUntouched(voice)
        XCTAssertFalse(vm.honorCards.contains(voice))
    }

    func testATouchedVoiceCardWaitsToBeDismissed() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        drive(fix(lon: 300 / 111_320, seconds: 200))
        let voice = vm.activeVoice!
        vm.showCard(for: voice)
        vm.touchCard(voice)

        player.onFinished?()
        vm.retireIfUntouched(voice)
        XCTAssertTrue(vm.honorCards.contains(voice))

        vm.dismissTopCard()
        XCTAssertFalse(vm.honorCards.contains(voice))
    }
}

extension ActiveWalkHonorTests {

    func testScrubbingACardWhoseVoiceIsNotPlayingStartsItThenSeeks() {
        begin()
        drive(fix(lon: 0, seconds: 0))
        let voice = vm.way!.moments.first { $0.id == "voice-1" }!
        XCTAssertNil(vm.activeVoice)

        vm.seekVoice(voice, toFraction: 0.5)
        XCTAssertEqual(vm.activeVoice, voice)
        XCTAssertEqual(player.played, [recordingURL])
        XCTAssertEqual(player.seeks, [0.5])

        vm.seekVoice(voice, toFraction: 0.25)
        XCTAssertEqual(player.played.count, 1, "the playing voice is scrubbed, not restarted")
        XCTAssertEqual(player.seeks, [0.5, 0.25])
    }

    func testCyclingTheVoiceRateClimbsTheLadderAndWrapsToOne() {
        begin()
        XCTAssertEqual(vm.voiceRate, 1)
        vm.cycleVoiceRate()
        vm.cycleVoiceRate()
        XCTAssertEqual(vm.voiceRate, 1.5)
        XCTAssertEqual(player.rates, [1, 1.25, 1.5])
        vm.cycleVoiceRate()
        vm.cycleVoiceRate()
        XCTAssertEqual(vm.voiceRate, 1)
        XCTAssertEqual(player.rates.last, 1)
    }
}

extension ActiveWalkHonorTests {

    func testTheDirectionTickTurnsWithTheCompassAndHidesWithoutIt() {
        let voice = vm.way!.moments.first { $0.id == "voice-1" }!
        begin()
        XCTAssertEqual(heading.starts, 1, "the compass starts with the engine")
        drive(fix(lon: 0, seconds: 0))
        XCTAssertNil(vm.relativeBearing(to: voice), "no tick before the compass settles")

        // The voice lies due east; facing 30° east of north it is 60° to the right.
        heading.subject.send(30)
        settleCombineSchedulers()
        XCTAssertEqual(vm.relativeBearing(to: voice) ?? -1, 60, accuracy: 0.5)

        heading.subject.send(nil)
        settleCombineSchedulers()
        XCTAssertNil(vm.relativeBearing(to: voice))

        vm.stop()
        XCTAssertEqual(heading.stops, 1, "teardown stops the compass")
    }

    func testTappingAHeaderFliesTheMapThereAndAgainBringsItHome() {
        begin()
        let voice = vm.way!.moments.first { $0.id == "voice-1" }!
        let sit = vm.way!.moments.first { $0.id == "sit-1" }!
        XCTAssertNil(vm.honorFocus)

        vm.toggleFocus(on: voice)
        XCTAssertEqual(vm.honorFocus?.longitude ?? -1, 300 / 111_320, accuracy: 1e-9)
        XCTAssertTrue(vm.isFocused(on: voice))
        XCTAssertFalse(vm.isFocused(on: sit), "its tap would go there, not back")
        vm.toggleFocus(on: sit)
        XCTAssertEqual(vm.honorFocus?.longitude ?? -1, 500 / 111_320, accuracy: 1e-9, "another header jumps straight there")
        vm.toggleFocus(on: sit)
        XCTAssertNil(vm.honorFocus)

        vm.showCard(for: voice)
        vm.toggleFocus(on: voice)
        vm.dismissTopCard()
        XCTAssertNil(vm.honorFocus, "dismissing the card takes the map home")
    }
}
