import XCTest
@testable import Pilgrim

/// Doors that led nowhere and a map that moved when it shouldn't.
final class HonorSmallFixesTests: XCTestCase {

    // MARK: - The picker (#110)

    func testAnArchivedWalkIsNotOfferedToWalkAgain() {
        let id = UUID()
        let walk = WalkDataFactory.makeWalk(uuid: id, distance: 3_000)
        XCTAssertTrue(OwnWalkPicker.isWalkable(walk))

        UserPreferences.markWalkArchived(uuid: id, archivedAt: Date())
        defer { UserPreferences.unmarkWalkArchived(uuid: id) }

        XCTAssertFalse(OwnWalkPicker.isWalkable(walk), "its route is gone")
    }

    // MARK: - The catalog (#121)

    private let frances = PilgrimageCatalogEntry(
        id: "camino-frances", name: "Camino Francés", names: [:], country: "ES", region: nil,
        distanceKm: 764, tradition: nil, stageCount: 33, bytes: 1)

    private func installed(_ id: String) -> PilgrimagePackageManager.Installed {
        PilgrimagePackageManager.Installed(routeId: id, release: "v1.0.0", route: PilgrimageRoute(
            id: id, name: "Kumano Kodo", names: [:], country: "JP", region: nil, distanceKm: 38,
            stageCount: 4, tradition: nil, summary: nil, stampHours: nil, stages: []))
    }

    func testAnInstalledRouteIsListedWithNoCatalogAtAll() throws {
        let groups = PilgrimageCatalogModel.groups(catalog: nil, installed: installed("kumano"))

        let entry = try XCTUnwrap(groups.first?.entries.first)
        XCTAssertEqual(entry.id, "kumano")
        XCTAssertEqual(entry.name, "Kumano Kodo")
        XCTAssertEqual(entry.stageCount, 4)
    }

    /// Its own release goes with it: against the catalog's it would offer an
    /// Update the catalog has no files for.
    func testAnInstalledRouteTheCatalogDropsKeepsItsDoor() throws {
        let catalog = PilgrimageCatalog(release: "v2.0.0", routes: [frances])
        let groups = PilgrimageCatalogModel.groups(catalog: catalog, installed: installed("kumano"))

        XCTAssertEqual(groups.flatMap(\.entries).map(\.id), ["kumano", "camino-frances"])
        let kumano = try XCTUnwrap(groups.first?.entries.first)
        XCTAssertEqual(PilgrimageCatalogModel.release(for: kumano, catalog: catalog, installed: installed("kumano")), "v1.0.0")
        XCTAssertEqual(PilgrimageCatalogModel.release(for: frances, catalog: catalog, installed: installed("kumano")), "v2.0.0")
    }

    func testAnInstalledRouteTheCatalogListsAppearsOnce() {
        let catalog = PilgrimageCatalog(release: "v2.0.0", routes: [frances])
        XCTAssertEqual(PilgrimageCatalogModel.groups(catalog: catalog, installed: installed("camino-frances")), catalog.groups)
        XCTAssertEqual(PilgrimageCatalogModel.groups(catalog: catalog, installed: nil), catalog.groups)
    }

    /// An index whose every row was refused, and that names no pilgrimages:
    /// the sheet then says the routes are out of reach, with a way to retry.
    func testACatalogWithNoRoutesHasNothingToList() {
        XCTAssertTrue(PilgrimageCatalogModel.groups(catalog: PilgrimageCatalog(release: "v2.0.0", routes: []), installed: nil).isEmpty)
    }

    /// The page may open from the phone's own copy before the catalog lands.
    /// An Update then needs the catalog's stage count along with its release.
    func testAPageOpenedFromThePhoneTakesTheCatalogsEntryOnceThereIsOne() {
        let kumano = PilgrimageCatalogEntry(
            id: "kumano", name: "Kumano Kodo", names: [:], country: "JP", region: nil,
            distanceKm: 40, tradition: nil, stageCount: 5, bytes: 1)
        let catalog = PilgrimageCatalog(release: "v2.0.0", routes: [frances, kumano])
        let opened = PilgrimageCatalogModel.groups(catalog: nil, installed: installed("kumano"))[0].entries[0]

        XCTAssertEqual(PilgrimageCatalogModel.current(opened, in: nil).stageCount, 4)
        XCTAssertEqual(PilgrimageCatalogModel.current(opened, in: catalog).stageCount, 5)
    }

    // MARK: - Words (#109, #122)

    func testATemperatureJustUnderZeroReadsZero() {
        XCTAssertEqual(WeatherSnapshot.formatTemperature(-0.3, imperial: false), "0°C")
        XCTAssertEqual(WeatherSnapshot.formatTemperature(-17.9, imperial: true), "0°F")
        XCTAssertEqual(WeatherSnapshot.formatTemperature(8.5, imperial: false), "8°C")
    }

    private func way(source: WaySource, expires: Date? = nil, moments: [WayMoment] = []) -> Way {
        Way(id: "w", source: source, title: "t", departedAt: Date(), tzIdentifier: nil, expires: expires, route: [],
            totalDistanceMeters: 0, theirActiveSeconds: 0, moments: moments, weather: nil)
    }

    private let voice = WayMoment(id: "voice-1", frac: 0.1, at: nil,
                                  kind: .voice(endFrac: 0.2, duration: 5, kind: .spoken, media: .file("a")))

    /// An own walk's voices are its own recordings, and a share's leave when
    /// it expires, not when a file is missing.
    func testOnlyAnExpiredSharesVoicesHaveReturnedToTheTrail() throws {
        let now = Date()
        let share = WaySource.share(id: "s", pageURL: try XCTUnwrap(URL(string: "https://walk.pilgrimapp.org/s")))
        XCTAssertFalse(way(source: .ownWalk(UUID()), moments: [voice]).hasReturnedToTrail(at: now))
        XCTAssertFalse(way(source: share, expires: now.addingTimeInterval(60), moments: [voice]).hasReturnedToTrail(at: now))
        XCTAssertTrue(way(source: share, expires: now, moments: [voice]).hasReturnedToTrail(at: now))
        XCTAssertFalse(way(source: share, expires: now).hasReturnedToTrail(at: now), "it had none")
    }

    func testMinutesReadOneAsOne() {
        let sit = WayMoment(id: "sit-1", frac: 0, at: nil, kind: .meditation(minutes: 1, isEstimate: false))
        let rest = WayMoment(id: "rest-1", frac: 0, at: nil, kind: .rest(minutes: 0))
        XCTAssertEqual(WayMomentHeader.kicker(for: sit), "they sat here for 1 minute")
        XCTAssertEqual(WayMomentHeader.kicker(for: rest), "they rested here 1 minute")
    }

    func testTheMeditationScreenRepeatsWhatTheCardSaid() {
        XCTAssertEqual(SuggestedSitting(minutes: 12).caption, "they sat here 12 minutes")
        XCTAssertEqual(SuggestedSitting(minutes: 12, isEstimate: true).caption, "they sat here about 12 minutes")
        XCTAssertEqual(SuggestedSitting(minutes: 5, isStage: true).caption, "a place to sit 5 minutes")
    }

    func testTheLockScreenNamesNoOneOnAStage() {
        func line(_ kind: HonorWayKind?) -> String {
            HonorGlanceState(distanceRemainingBucketMeters: 0, isOnWay: true, isArrived: true, way: kind).arrivedLine
        }
        XCTAssertEqual(line(.stage), "the stage, walked")
        XCTAssertEqual(line(.own), "this way, walked again")
        XCTAssertEqual(line(nil), "their way, walked")
    }

    /// An activity begun by the version before carries no `way`.
    func testAnOlderLockScreenStateStillDecodes() throws {
        let json = Data(#"{"distanceRemainingBucketMeters":400,"isOnWay":true,"isArrived":false}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(HonorGlanceState.self, from: json).way)
    }

    func testAnOwnWalksSummarySpeaksOfNoOneElse() {
        XCTAssertEqual(HonorSummarySection.deltaLine(180, isOwnWalk: true), "3 minutes shorter than before")
        XCTAssertEqual(HonorSummarySection.deltaLine(-60, isOwnWalk: true), "1 minute longer than before")
        XCTAssertEqual(HonorSummarySection.deltaLine(20, isOwnWalk: true), "it took you as long as before")
    }

    // MARK: - VoiceOver (#108)

    func testTheCardHeaderIsReadAsItIsShown() {
        let rest = WayMoment(id: "rest-1", frac: 0, at: nil, kind: .rest(minutes: 12))
        XCTAssertEqual(WayMomentHeader.spokenLabel(for: rest, subline: "120 m away · Rúa do Franco"),
                       "they rested here 12 minutes, 120 m away · Rúa do Franco")
        let unnamed = WayMoment(id: "waypoint-1", frac: 0, at: nil, kind: .waypoint(label: "", icon: "leaf"))
        XCTAssertNil(WayMomentHeader.spokenLabel(for: unnamed, subline: nil), "the card then says what a tap does")
    }

    // MARK: - The map's fit (#94)

    /// Past the most a card may cover, a taller card changes nothing, and
    /// must not pull a map the walker has moved back to the fit.
    func testACardTallerThanTheFitAllowsLeavesTheMapAlone() {
        XCTAssertEqual(PilgrimMapView.fittedInset(400, mapHeight: 600), PilgrimMapView.fittedInset(460, mapHeight: 600))
        XCTAssertEqual(PilgrimMapView.fittedInset(200, mapHeight: 600), 200)
        XCTAssertEqual(PilgrimMapView.fittedInset(200, mapHeight: 100), 0)
    }
}
