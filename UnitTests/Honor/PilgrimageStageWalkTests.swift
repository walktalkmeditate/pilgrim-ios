import XCTest
import Combine
import CoreLocation
@testable import Pilgrim

/// Walking a stage: what the engine, the view model, and the coordinator do
/// differently when the Way came from a pilgrimage package.
final class PilgrimageStageWalkTests: XCTestCase {

    /// No sound may leave the test host, and the shared player would outlive
    /// the walk that started it.
    private final class SilentVoicePlayer: WayVoicePlaying {
        var onFinished: (() -> Void)?
        func play(url: URL, volume: Float) {}
        func pause() {}
        func resume() {}
        func stop() {}
        func seek(toFraction fraction: Double) {}
        func setRate(_ rate: Float) {}
    }

    /// A compass that never asks CoreLocation for one.
    private final class StubHeading: HeadingProviding {
        private let subject = CurrentValueSubject<Double?, Never>(nil)
        var headingPublisher: AnyPublisher<Double?, Never> { subject.eraseToAnyPublisher() }
        func start() {}
        func stop() {}
    }

    let start = Date(timeIntervalSince1970: 1_000_000)

    private var dir: URL!
    /// Every Way below is written here, never into the shared store. Not
    /// private: `PilgrimageStageWalkTests+Replies.swift` writes into it too.
    var store: WayStore!
    /// The walk the current test drove, so teardown can end it: a view model
    /// left running keeps its engine, its compass, and its subscriptions.
    private var vm: ActiveWalkViewModel?
    private var hapticAttempts = 0

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = WayStore(baseDirectory: dir)
    }

    override func tearDown() {
        vm?.cancel()
        vm = nil
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    /// Nothing a stage walk does may reach a shared singleton or the device:
    /// the store is this test's own, haptics are off, the voice is silent, and
    /// the compass is a stub.
    private func stageSenses() -> HonorSenses {
        let store = self.store!
        var senses = HonorSenses()
        senses.store = { store }
        // Asked only on the way to a haptic, so the count is every tap the
        // walk tried to give; answering false keeps the device still.
        senses.isAppActive = { [weak self] in
            self?.hapticAttempts += 1
            return false
        }
        senses.makeVoicePlayer = { SilentVoicePlayer() }
        senses.makeHeadingProvider = { StubHeading() }
        return senses
    }

    /// Builds the view model and hands it to teardown in one step, so no test
    /// can forget to end the walk it started.
    func honorWalk(way: Way) -> ActiveWalkViewModel {
        let model = ActiveWalkViewModel(mode: .honor, way: way, honorSenses: stageSenses())
        vm = model
        return model
    }

    /// A playable file under the app's Documents directory, where a reply is
    /// resolved from, removed when the test ends.
    func writeSilentRecording(relativePath: String) throws -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let recording = docs.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: recording.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        _ = try TestAudioFile.writeSilentAudioFile(to: recording)
        addTeardownBlock { try? FileManager.default.removeItem(at: recording) }
        return recording
    }

    /// A 1 km stage running east along the equator, so every distance below
    /// is arithmetic: 0.000898° of longitude is 100 m.
    func stageWay(index: Int = 0, marks: [WayMark] = []) -> Way {
        var moment = WayMoment(id: "wp-orisson", frac: 0.3, at: WayCoordinate(lat: 0, lon: 300 / 111_320),
                               kind: .waypoint(label: "Vierge d'Orisson", icon: "building.columns"))
        moment.text = "A shepherd carried this Madonna up from Lourdes."
        moment.names = ["eu": "Orissongo Ama Birjina", "fr": "Vierge d'Orisson"]
        moment.sitMinutes = 5
        moment.pin = WayCoordinate(lat: 0.0002, lon: 300 / 111_320)
        var way = Way(
            id: WayStore.stageWayId(routeId: "camino-frances", stageIndex: index),
            source: .pilgrimage(routeId: "camino-frances", stageIndex: index),
            title: "Saint-Jean-Pied-de-Port to Roncesvalles",
            departedAt: start, tzIdentifier: "Europe/Madrid", expires: nil,
            route: (0...10).map { WayPoint(lat: 0, lon: Double($0) * 0.000898, alt: nil, t: Double($0) * 60) },
            totalDistanceMeters: 1000, theirActiveSeconds: 600,
            moments: [moment], weather: nil)
        way.marks = marks
        way.stage = WayStage(
            routeId: "camino-frances", index: index, count: 33,
            name: "Saint-Jean-Pied-de-Port to Roncesvalles", theme: "Initiation",
            narrative: "The Pyrenees are the first question the way asks.",
            closing: "You crossed a border on foot.",
            warnings: ["The Napoleon Route closes in winter."],
            distanceKm: 24.2, gainMeters: 1419, hours: WayStageHours(min: 7, max: 9), difficulty: "hard",
            start: WayStagePlace(name: "Saint-Jean-Pied-de-Port", at: WayCoordinate(lat: 0, lon: 0)),
            end: WayStagePlace(name: "Roncesvalles", at: WayCoordinate(lat: 0, lon: 0.00898)))
        return way
    }

    func testTheEngineReportsWhetherItEverAnchoredOnTheWay() {
        let engine = HonorEngine(way: stageWay(), softTapEnabled: false, voicesEnabled: false)
        XCTAssertFalse(engine.isAnchoredOnWay, "no fix yet")
        // A kilometre north of the line: Begin falls back to frac 0.
        engine.processLocation(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0.01, longitude: 0),
                                          altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
                                          timestamp: start))
        XCTAssertFalse(engine.isAnchoredOnWay, "the frac-0 fallback is not a stage joined")
        engine.processLocation(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0.000898),
                                          altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
                                          timestamp: start.addingTimeInterval(60)))
        XCTAssertTrue(engine.isAnchoredOnWay)
    }

    func testTheOutcomeSurvivesTeardown() {
        let vm = honorWalk(way: stageWay())
        vm.builder.setStatus(.ready)
        vm.startRecording()
        let engine = try? XCTUnwrap(vm.honorEngine)
        engine?.processLocation(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0.002694),
                                           altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
                                           timestamp: start))
        vm.teardownHonor()
        let outcome = vm.honorStageOutcome
        XCTAssertNotNil(outcome, "the engine is gone by the time the walk is saved")
        XCTAssertEqual(outcome?.progressFrac ?? 0, 0.3, accuracy: 0.02)
        XCTAssertFalse(outcome?.arrived ?? true)
    }

    func testNoOutcomeWithoutAnAnchor() {
        let vm = honorWalk(way: stageWay())
        vm.builder.setStatus(.ready)
        vm.startRecording()
        vm.honorEngine?.processLocation(
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0.01, longitude: 0),
                       altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: start))
        vm.teardownHonor()
        XCTAssertNil(vm.honorStageOutcome)
    }

    @MainActor
    func testTheCoordinatorWritesTheStageIntoTheRoutesLedger() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let store = WayStore(baseDirectory: dir)
        let ledgers = PilgrimageLedgerStore(store: store)
        let coordinator = MainCoordinator()
        coordinator.pilgrimageLedgers = ledgers

        coordinator.recordStageWalk(way: stageWay(index: 4),
                                    outcome: HonorStageOutcome(progressFrac: 0.58, arrived: false),
                                    at: start)

        let ledger = try XCTUnwrap(ledgers.load(routeId: "camino-frances"))
        XCTAssertEqual(ledger.stages["4"]?.name, "Saint-Jean-Pied-de-Port to Roncesvalles")
        XCTAssertEqual(ledger.stages["4"]?.stoppedAtFrac ?? 0, 0.58, accuracy: 0.001)
        XCTAssertEqual(ledger.stages["4"]?.completed, false)
        XCTAssertEqual(ledger.next(stageCount: 33), PilgrimageLedger.Next(index: 0, resumeFrac: nil),
                       "stages 0 to 3 are still unwalked")
    }

    @MainActor
    func testNothingIsWrittenForAWayThatIsNotAStageOrAWalkThatNeverJoined() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let ledgers = PilgrimageLedgerStore(store: WayStore(baseDirectory: dir))
        let coordinator = MainCoordinator()
        coordinator.pilgrimageLedgers = ledgers

        coordinator.recordStageWalk(way: stageWay(), outcome: nil, at: start)
        XCTAssertNil(ledgers.load(routeId: "camino-frances"))

        var notAStage = stageWay()
        notAStage.stage = nil
        coordinator.recordStageWalk(way: notAStage,
                                    outcome: HonorStageOutcome(progressFrac: 1, arrived: true), at: start)
        XCTAssertNil(ledgers.load(routeId: "camino-frances"))
    }
}

extension PilgrimageStageWalkTests {

    func testTheStageLineStandsWhereADateWould() {
        let way = stageWay()
        XCTAssertEqual(WayStageLine.line(for: way),
                       "stage 1 of 33 · \(StatsHelper.string(for: 24_200, unit: UnitLength.meters, type: .distance)) · hard")
        var notAStage = way
        notAStage.stage = nil
        XCTAssertNil(WayStageLine.line(for: notAStage), "a shared walk still shows its date")
        XCTAssertTrue(way.isPilgrimageStage)
        XCTAssertFalse(notAStage.isPilgrimageStage)
    }

    /// The engine's `softTapEnabled` is what actually gates the soft tap —
    /// driving fixes off the line and reading `softTapCaption` can't prove
    /// this, since the first fix anchors by fallback (no soft tap while
    /// approaching) and the view model's engine runs on the real clock, so
    /// the 120 s window never elapses in a synchronous test either way.
    func testAStageWalksWithNoCompanionAndNoSoftTap() {
        UserPreferences.honorSoftTapEnabled.value = true
        addTeardownBlock { UserPreferences.honorSoftTapEnabled.delete() }
        let vm = honorWalk(way: stageWay())
        vm.builder.setStatus(.ready)
        vm.startRecording()
        XCTAssertNotNil(vm.honorEngine)
        XCTAssertNil(vm.companionCoordinate, "the stage's own voice walks with you, not a dot")
        XCTAssertEqual(vm.honorEngine?.softTapEnabled, false, "a stage has no companion to be off the way from")
        vm.teardownHonor()
    }

    /// The positive control for the assertion above: an own walk keeps both
    /// its companion dot and the soft tap the preference asked for.
    func testAnOwnWalkWayKeepsItsCompanion() {
        UserPreferences.honorSoftTapEnabled.value = true
        addTeardownBlock { UserPreferences.honorSoftTapEnabled.delete() }
        var way = stageWay()
        way.stage = nil
        let vm = honorWalk(way: way)
        vm.builder.setStatus(.ready)
        vm.startRecording()
        vm.honorEngine?.processLocation(
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                       altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: start))
        XCTAssertNotNil(vm.companionCoordinate)
        XCTAssertEqual(vm.honorEngine?.softTapEnabled, true, "an own walk still has a companion to fall off the way from")
        vm.teardownHonor()
    }

    func testTheArrivalCardForAStageNamesTheStageAndCarriesNoDelta() {
        let card = HonorArrivalCard(wayTitle: "Saint-Jean-Pied-de-Port to Roncesvalles",
                                    voicesHeard: 0, placesPassed: 3, theirSeconds: 0, yourSeconds: 0,
                                    stageName: "Saint-Jean-Pied-de-Port to Roncesvalles",
                                    distanceWalkedMeters: 24_200)
        XCTAssertEqual(HonorArrivalCardView.title(for: card), "you walked the stage")
        XCTAssertTrue(HonorArrivalCardView.line(for: card).contains("3 places passed"))
        XCTAssertTrue(HonorArrivalCardView.line(for: card)
            .contains(StatsHelper.string(for: 24_200, unit: UnitLength.meters, type: .distance)))

        let sharedWalk = HonorArrivalCard(wayTitle: "Rúa do Franco → Obradoiro", voicesHeard: 2,
                                          placesPassed: 1, theirSeconds: 600, yourSeconds: 540,
                                          stageName: nil, distanceWalkedMeters: 900)
        XCTAssertEqual(HonorArrivalCardView.title(for: sharedWalk), "you walked their way")
    }

    func testTheSummaryForAStageReadsKilometresAndNoCompanionDelta() {
        var led = PilgrimageLedger(routeId: "camino-frances")
        led.record(stageIndex: 0, name: "Saint-Jean-Pied-de-Port to Roncesvalles", distanceKm: 24.2,
                   outcome: HonorStageOutcome(progressFrac: 0.58, arrived: false), at: start)
        let walk = WalkDataFactory.makeWalk(
            uuid: UUID(), startDate: start, endDate: start.addingTimeInterval(3600),
            workoutEvents: [TempWalkEvent(uuid: nil, eventType: .honorMode, timestamp: start)])
        let data = HonorSummaryModel.summaryData(
            for: walk, way: stageWay(),
            link: WayLink(wayId: "pilgrimage:camino-frances:0", theirSeconds: 600, yourSeconds: 540),
            replies: [:], ledger: led)
        XCTAssertNil(data?.arrivedBeforeTheirsSeconds, "a stage has no companion to arrive before")
        let line = try? XCTUnwrap(data?.stageProgressLine)
        XCTAssertEqual(line?.hasSuffix("of the stage"), true, line ?? "nil")
        XCTAssertTrue(line?.contains(StatsHelper.string(for: 24.2 * 0.58 * 1000, unit: UnitLength.meters, type: .distance)) ?? false, line ?? "nil")
    }

    /// The summary block opens with a kicker that says "in their steps".
    /// A stage has no "their", and the flag is carried explicitly rather than
    /// inferred from the progress line — a walk that earned no ledger entry
    /// is still a stage walk.
    func testTheSummaryKickerDropsTheirStepsForAStage() throws {
        let walk = WalkDataFactory.makeWalk(
            uuid: UUID(), startDate: start, endDate: start.addingTimeInterval(3600),
            workoutEvents: [TempWalkEvent(uuid: nil, eventType: .honorMode, timestamp: start)])

        let stageData = try XCTUnwrap(HonorSummaryModel.summaryData(
            for: walk, way: stageWay(), link: nil, replies: [:], ledger: nil))
        XCTAssertTrue(stageData.isPilgrimageStage)
        XCTAssertNil(stageData.stageProgressLine, "no ledger entry, but still a stage")
        XCTAssertEqual(HonorSummarySection.kicker(for: stageData), "the stage you walked")

        var notAStage = stageWay()
        notAStage.stage = nil
        let shared = try XCTUnwrap(HonorSummaryModel.summaryData(
            for: walk, way: notAStage, link: nil, replies: [:], ledger: nil))
        XCTAssertFalse(shared.isPilgrimageStage)
        XCTAssertEqual(HonorSummarySection.kicker(for: shared), "in their steps")
        XCTAssertEqual(HonorSummarySection.deltaLine(180, isOwnWalk: false), "they arrived 3 minutes after you")

        let removed = try XCTUnwrap(HonorSummaryModel.summaryData(
            for: walk, way: nil, link: nil, replies: [:], ledger: nil))
        XCTAssertFalse(removed.isPilgrimageStage, "a Way that is gone says nothing about stages")
    }
}

extension PilgrimageStageWalkTests {

    private func waypoint(names: [String: String]?, label: String = "Vierge d'Orisson",
                          text: String? = nil, sitMinutes: Int? = nil) -> WayMoment {
        var moment = WayMoment(id: "wp-x", frac: 0.3, at: WayCoordinate(lat: 0, lon: 0),
                               kind: .waypoint(label: label, icon: "building.columns"))
        moment.names = names
        moment.text = text
        moment.sitMinutes = sitMinutes
        return moment
    }

    func testTheLocalNameFollowsAFixedOrderAndNeverEchoesTheLabel() {
        XCTAssertEqual(WayMomentHeader.localName(for: waypoint(names: ["es": "Virgen de Orisson",
                                                                      "eu": "Orissongo Ama Birjina",
                                                                      "fr": "Vierge d'Orisson"])),
                       "Orissongo Ama Birjina", "eu comes first")
        XCTAssertEqual(WayMomentHeader.localName(for: waypoint(names: ["es": "Virgen de Orisson",
                                                                      "fr": "Vierge d'Orisson"])),
                       "Virgen de Orisson", "the French name is the label; es is next in order")
        XCTAssertNil(WayMomentHeader.localName(for: waypoint(names: ["fr": "Vierge d'Orisson"])),
                     "the only local name is the label itself")
        XCTAssertNil(WayMomentHeader.localName(for: waypoint(names: nil)))
        XCTAssertNil(WayMomentHeader.localName(for: waypoint(names: ["ru": "Орисон"])),
                     "a language outside the order is not shown")
        XCTAssertEqual(WayMomentHeader.localName(for: waypoint(names: ["en": "Virgin of Orisson",
                                                                      "es": "Virgen de Orisson"])),
                       "Virgen de Orisson", "English is never the local name")
        XCTAssertNil(WayMomentHeader.localName(for: waypoint(names: ["en": "Virgin of Orisson"])))
    }

    func testThePlaceCopyChangesForAStage() {
        XCTAssertEqual(WayMomentHeader.placeCopy(for: waypoint(names: nil), isStage: true),
                       "A place on the way.")
        XCTAssertEqual(WayMomentHeader.placeCopy(for: waypoint(names: nil), isStage: false),
                       "A place they marked.")
        XCTAssertEqual(WayMomentHeader.placeCopy(for: waypoint(names: nil, text: "A shepherd carried this Madonna."),
                                                 isStage: true),
                       "A shepherd carried this Madonna.")
    }

    func testAPinDrawsAtItsOwnCoordinateWhileTheTriggerStaysOnTheLine() {
        let way = stageWay()
        let pins = PilgrimMapView.wayPins(for: way, heardVoiceIDs: [])
        let pin = try? XCTUnwrap(pins.first { $0.kind.wayMomentID == "wp-orisson" })
        XCTAssertEqual(pin?.coordinate.latitude ?? 0, 0.0002, accuracy: 1e-9, "drawn at `pin`")
        XCTAssertEqual(way.moments[0].at?.lat, 0, "triggered on the line")
    }
}

extension PilgrimageStageWalkTests {

    func testWaterAheadBorrowsTheCaptionLineAndNothingElse() {
        let mark = WayMark(id: "wp-fuente", kind: .water, name: "Fuente de Roldán",
                           at: WayCoordinate(lat: 0, lon: 500 / 111_320), frac: 0.5, offLineMeters: 12)
        let vm = honorWalk(way: stageWay(marks: [mark]))
        vm.builder.setStatus(.ready)
        vm.startRecording()

        vm.handleHonorEvent(.markAhead(mark: mark, meters: 280))

        XCTAssertEqual(vm.softTapCaption, "water in \(WayDistance.string(meters: 280))")
        XCTAssertTrue(vm.honorCards.isEmpty, "a mark is never a card")
    }

    /// The stamp office borrows the same line and adds nothing to the screen.
    func testTheStampNoticeBorrowsTheCaptionLineAndNothingElse() {
        var temple = WayMoment(id: "temple-10", frac: 0.9, at: WayCoordinate(lat: 0, lon: 900 / 111_320),
                               kind: .waypoint(label: "Kirihata-ji", icon: "seal"))
        temple.text = "Temple 10 · Koyasan Shingon · stamp available (¥500)"
        var way = stageWay()
        way.stampHours = WayStampHours(opensMinutes: 8 * 60, closesMinutes: 17 * 60)
        let vm = honorWalk(way: way)
        vm.builder.setStatus(.ready)
        vm.startRecording()

        let before = hapticAttempts

        vm.handleHonorEvent(.stampAhead(temple: temple, meters: 3200))

        XCTAssertEqual(vm.softTapCaption,
                       WayStampNotice.caption(templeNumber: 10, closesMinutes: 17 * 60, meters: 3200))
        XCTAssertTrue(vm.honorCards.isEmpty, "a notice is never a card")
        XCTAssertEqual(hapticAttempts - before, 1, "the line comes with its one soft tap")
    }

    /// Belt and braces behind the tracker's own gate: a Way with no hours
    /// can put nothing on the line even if an event somehow reached it —
    /// and a tap with nothing to read would be a tap about nothing.
    func testAWayWithoutStampHoursPutsNothingOnTheLineAndTapsNothing() {
        var temple = WayMoment(id: "temple-10", frac: 0.9, at: WayCoordinate(lat: 0, lon: 900 / 111_320),
                               kind: .waypoint(label: "Kirihata-ji", icon: "seal"))
        temple.text = "Temple 10 · Koyasan Shingon · stamp available (¥500)"
        let vm = honorWalk(way: stageWay())
        vm.builder.setStatus(.ready)
        vm.startRecording()
        let before = hapticAttempts

        vm.handleHonorEvent(.stampAhead(temple: temple, meters: 3200))

        XCTAssertNil(vm.softTapCaption)
        XCTAssertEqual(hapticAttempts - before, 0, "no caption, no tap")
    }
}

extension PilgrimageStageWalkTests {

    func testTheFactsLineReadsInTheWalkersOwnUnit() throws {
        let stage = try XCTUnwrap(stageWay().stage)
        let line = StageMorningCardModel.factsLine(for: stage)
        XCTAssertEqual(line, [
            StatsHelper.string(for: 24_200, unit: UnitLength.meters, type: .distance),
            "\(StatsHelper.string(for: 1419, unit: UnitLength.meters, type: .altitude, rounding: .wholeNumbers)) up",
            "7 to 9 hours",
            "hard"
        ].joined(separator: " · "))
    }

    func testTheWeatherLineIsSilentWithoutASnapshot() {
        // Pinned so the assertion reads the same on any simulator's locale
        // (`safeValue` otherwise falls back to the region's own unit system).
        UserPreferences.distanceMeasurementType.value = .kilometers
        addTeardownBlock { UserPreferences.distanceMeasurementType.delete() }
        XCTAssertNil(StageMorningCardModel.weatherLine(nil))
        let snapshot = WeatherSnapshot(condition: .clear, temperature: 9, humidity: 0.4, windSpeed: 1)
        let line = try? XCTUnwrap(StageMorningCardModel.weatherLine(snapshot))
        XCTAssertEqual(line?.hasPrefix("clear, "), true, line ?? "nil")
        XCTAssertEqual(line?.contains("9"), true, line ?? "nil")
    }
}

extension PilgrimageStageWalkTests {

    func testTheOfflineNoteIsSaidOnceAndOnlyForAStage() {
        XCTAssertEqual(HonorOverviewModel.offlineNote(isStage: true, isConnected: false, alreadyShown: false),
                       "map tiles need a connection; the way itself is on your phone.")
        XCTAssertNil(HonorOverviewModel.offlineNote(isStage: true, isConnected: false, alreadyShown: true),
                     "said once")
        XCTAssertNil(HonorOverviewModel.offlineNote(isStage: true, isConnected: true, alreadyShown: false),
                     "the tiles are coming")
        XCTAssertNil(HonorOverviewModel.offlineNote(isStage: false, isConnected: false, alreadyShown: false),
                     "a shared walk offline has a different problem: its voices")
    }
}

extension PilgrimageStageWalkTests {

    private func shareWay() -> Way {
        Way(id: "share:9mYhRL7GWx", source: .share(id: "9mYhRL7GWx",
                                                   pageURL: URL(string: "https://walk.pilgrimapp.org/9mYhRL7GWx")!),
            title: "Rúa do Franco → Obradoiro", departedAt: start, tzIdentifier: nil, expires: nil,
            route: [WayPoint(lat: 0, lon: 0, alt: nil, t: 0), WayPoint(lat: 0, lon: 0.001, alt: nil, t: 60)],
            totalDistanceMeters: 111, theirActiveSeconds: 60, moments: [], weather: nil)
    }

    /// A stage's Way is one file of an installed package: Settings deleting it
    /// would leave `route.json` and `release.txt` behind, and the route screen
    /// would still offer a route with no stages under it. The route screen owns
    /// a package's whole life, so the list never shows one — and "Delete all
    /// Ways", which walks exactly the listed array, cannot reach one.
    func testTheWaysListNeitherShowsAnInstalledStageNorTakesItWithTheRest() throws {
        try store.save(stageWay())
        try store.save(shareWay())
        XCTAssertEqual(store.list().count, 2, "both are in the store")

        let listed = WaysListModel.listable(store.list())
        XCTAssertEqual(listed.map(\.id), ["share:9mYhRL7GWx"], "only the shared walk is offered")

        listed.forEach { store.delete(id: $0.id) }
        XCTAssertNotNil(store.load(id: WayStore.stageWayId(routeId: "camino-frances", stageIndex: 0)),
                        "delete-all left the package's stage where the route screen can still find it")
        XCTAssertNil(store.load(id: "share:9mYhRL7GWx"))
    }
}
