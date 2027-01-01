import CoreStore
import XCTest
@testable import Pilgrim

/// Whatever takes a walk's route out of the database takes its pictures too.
final class EmakiForgettingTests: XCTestCase {
    private var files: EmakiSampleShelf!
    private var before: (stack: DataStack, shelf: EmakiShelf)!
    private let id = UUID()

    override func setUpWithError() throws {
        before = (DataManager.dataStack, DataManager.emakiShelf)
        files = EmakiSampleShelf()
        DataManager.emakiShelf = files.shelf
        DataManager.dataStack = DataStack(PilgrimV7.schema)
        try DataManager.dataStack.addStorageAndWait(InMemoryStore())
        UserPreferences.archivedWalkRegistry.value = [:]
        try DataManager.dataStack.perform(synchronous: { [id] transaction in
            let walk = transaction.create(Into<Walk>())
            walk._uuid .= id
            walk._startDate .= EmakiWalks.day(3, of: 330)
            walk._endDate .= EmakiWalks.day(3.1, of: 330)
            walk._distance .= 3000
            let photo = transaction.create(Into<WalkPhoto>())
            photo._uuid .= UUID()
            photo._localIdentifier .= "its own"
            photo._workout .= walk
        })
        files.shelf.keep(["its own": [[1, 2, 3]], "another's": [[4, 5, 6]]], edition: 0)
        for moon in [330, 331] { files.shelf.keep(EmakiSample.painting(), of: moon, key: "a", edition: 0) }
    }

    override func tearDown() {
        (DataManager.dataStack, DataManager.emakiShelf) = before
        UserPreferences.archivedWalkRegistry.value = [:]
        files.clean()
    }

    private func wait(_ work: (@escaping () -> Void) -> Void) {
        let done = expectation(description: "done")
        work { done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    func testDeletingAWalk_forgetsItsMoon() throws {
        let walk = try XCTUnwrap(DataManager.dataStack.fetchOne(From<Walk>()))
        wait { done in DataManager.deleteObject(object: walk) { _, _ in done() } }
        XCTAssertEqual(files.pictures, ["331_a"])
        XCTAssertEqual(Set(files.shelf.colors().keys), ["another's"])
    }

    func testArchivingAWalk_forgetsItsMoon() {
        wait { done in
            PilgrimPackageImporter.applyArchivedEntries([ArchivedWalkFixtures.archivedWalk(id: id)], dataStack: DataManager.dataStack) { _ in done() }
        }
        XCTAssertEqual(files.pictures, ["331_a"])
        XCTAssertEqual(Set(files.shelf.colors().keys), ["another's"])
        XCTAssertTrue(UserPreferences.isArchivedWalk(uuid: id))
    }

    func testReplacingAWalk_forgetsItsMoon() throws {
        let edited = NewWalk(
            workoutType: .walking, distance: 2000, steps: nil, startDate: EmakiWalks.day(3, of: 330), endDate: EmakiWalks.day(3.1, of: 330),
            isRace: false, comment: nil, isUserModified: true, finishedRecording: true, heartRates: [], routeData: [], pauses: [],
            workoutEvents: [], voiceRecordings: [], activityIntervals: [])
        edited.uuid = id
        wait { done in DataManager.replaceWalks(objects: [edited], dataStack: DataManager.dataStack) { _, _, _, _, _ in done() } }
        XCTAssertEqual(files.pictures, ["331_a"])
        XCTAssertEqual(Set(files.shelf.colors().keys), ["another's"])
    }

    /// The web editor sends every walk back, most of them just as they were.
    func testReplacingAWalkThatKeepsItsPhoto_keepsTheColors() throws {
        let same = try XCTUnwrap(DataManager.dataStack.fetchOne(From<Walk>())).asTemp
        wait { done in DataManager.replaceWalks(objects: [same], dataStack: DataManager.dataStack) { _, _, _, _, _ in done() } }
        XCTAssertEqual(Set(files.shelf.colors().keys), ["its own", "another's"])
    }

    /// Should the app end right after the walk is gone from the database, nothing may bring its route back at the next start.
    func testTheRouteIsGoneBeforeTheWalkIs() throws {
        let stack = try XCTUnwrap(DataManager.dataStack), same = try XCTUnwrap(stack.fetchOne(From<Walk>())).asTemp
        func check(_ name: String, _ work: (@escaping () -> Void) -> Void) {
            files.shelf.keep(routes: [EmakiWalks.walk(EmakiWalks.day(3, of: 330)) { $0.line = EmakiWalks.loop }], edition: files.shelf.edition)
            XCTAssertEqual(files.shelf.routes().count, 1, name)
            wait { done in
                work(done)
                // The database has only been asked so far, and its answer comes on this thread.
                XCTAssertEqual(files.shelf.routes(), [:], name)
            }
        }
        check("archive") { done in
            PilgrimPackageImporter.applyArchivedEntries([ArchivedWalkFixtures.archivedWalk(id: id)], dataStack: stack) { _ in done() }
        }
        check("replace") { done in DataManager.replaceWalks(objects: [same], dataStack: stack) { _, _, _, _, _ in done() } }
        let walk = try XCTUnwrap(stack.fetchOne(From<Walk>()))
        check("delete") { done in DataManager.deleteObject(object: walk) { _, _ in done() } }
        check("delete all") { done in DataManager.deleteAll { _, _ in done() } }
    }

    func testDeletingEverything_forgetsEverything() {
        wait { done in DataManager.deleteAll { _, _ in done() } }
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.shelf.folder.path))
    }
}
