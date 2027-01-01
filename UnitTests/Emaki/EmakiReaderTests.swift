import CoreStore
import os
import XCTest
@testable import Pilgrim

final class EmakiReaderTests: XCTestCase {
    private var stack: DataStack!

    override func setUpWithError() throws {
        stack = DataStack(PilgrimV7.schema)
        try stack.addStorageAndWait(InMemoryStore())
    }

    override func tearDown() { stack = nil }

    @discardableResult
    private func save(at start: Date = EmakiWalks.day(3, of: 330), fixes: [EmakiFix] = [], _ change: @escaping (Walk) -> Void = { _ in }) throws -> UUID {
        let id = UUID()
        try stack.perform(synchronous: { transaction in
            let walk = transaction.create(Into<Walk>())
            walk._uuid .= id
            walk._startDate .= start
            walk._endDate .= start.addingTimeInterval(3600)
            walk._distance .= 4200
            walk._meditateDuration .= 600
            walk._talkDuration .= 900
            walk._ascend .= 80
            change(walk)
            for fix in fixes {
                let sample = transaction.create(Into<RouteDataSample>())
                sample._uuid .= UUID()
                sample._latitude .= fix.latitude
                sample._longitude .= fix.longitude
                sample._altitude .= fix.altitude
                sample._timestamp .= fix.time
                sample._workout .= walk
            }
        })
        return id
    }

    func testWalk_comesOutWithItsNumbersAndRoute() async throws {
        let fixes = EmakiWalks.fixes(EmakiWalks.circle())
        try save(fixes: fixes.reversed()) { walk in
            walk._weatherCondition .= "snow"
            walk._weatherTemperature .= -3
            walk._favicon .= "leaf"
        }
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        XCTAssertEqual([walk.km, walk.sitMinutes, walk.talkMinutes, walk.climb], [4.2, 10, 15, 80])
        XCTAssertEqual(walk.condition, .snow)
        XCTAssertEqual(walk.temperature, -3)
        XCTAssertEqual(walk.mark, .peaceful)
        XCTAssertEqual(walk.latitude, fixes[0].latitude, "in order of time, whatever the order in the database")
        XCTAssertEqual(walk.line, EmakiLine(fixes))
    }

    func testTheIntentionComesAlongUntilTheWalkIsReleased() async throws {
        let id = try save { $0._comment .= "  For my grandmother\n" }
        try save(at: EmakiWalks.day(4, of: 330)) { $0._comment .= "  " }
        let walks = try await EmakiReader.walks(in: stack, archived: [])
        XCTAssertEqual(walks.map(\.intention), ["For my grandmother", nil])
        let released = try await EmakiReader.walks(in: stack, archived: [id.uuidString])
        XCTAssertNil(released[0].intention)
    }

    func testOnlyItsOwnRoute() async throws {
        try save(at: EmakiWalks.day(1, of: 330), fixes: EmakiWalks.fixes(EmakiWalks.circle()))
        try save(at: EmakiWalks.day(2, of: 330), fixes: EmakiWalks.fixes(EmakiWalks.straight()))
        let walks = try await EmakiReader.walks(in: stack, archived: [])
        XCTAssertEqual(walks.map(\.isLoop), [true, false])
    }

    func testEvents_becomeArrivals() async throws {
        let stack = try XCTUnwrap(stack)
        let id = try save()
        try stack.perform(synchronous: { transaction in
            let walk = try XCTUnwrap(transaction.fetchOne(From<Walk>().where(\._uuid == id)))
            for type in [WalkEvent.EventType.seekArrival, .seekArrival, .honorMode, .honorArrival] {
                let event = transaction.create(Into<WalkEvent>())
                event._uuid .= UUID()
                event._eventType .= type
                event._workout .= walk
            }
        })
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        XCTAssertEqual(walk.seekArrivals, 2)
        XCTAssertTrue(walk.isHonor)
        XCTAssertTrue(walk.honorArrival)
    }

    /// An imported file may hold anything.
    func testNumbersThatCannotBeReal_areLeftOut() async throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.circle())
        (fixes[0].latitude, fixes[0].longitude) = (-180, -180)
        fixes[1].longitude = 1e19
        try save(fixes: fixes) { walk in
            walk._talkDuration .= 1e21
            walk._meditateDuration .= -600
        }
        let walks = try await EmakiReader.walks(in: stack, archived: []), walk = try XCTUnwrap(walks.first)
        XCTAssertEqual(walk.latitude, fixes[2].latitude)
        XCTAssertEqual(walk.longitude, fixes[2].longitude)
        XCTAssertEqual(walk.sitMinutes, 0)
        let book = EmakiBook(walks, ledger: .init(), wishes: EmakiWishes(), now: EmakiWalks.day(20, of: 330))
        XCTAssertNotNil(EmakiPainter.paint(book.composition(of: book.leaves[0]) { _ in nil }))
    }

    func testPhotosWaypointsAndWeather_comeAlong() async throws {
        let stack = try XCTUnwrap(stack)
        let id = try save { walk in
            walk._weatherHumidity .= 0.7
            walk._weatherWindSpeed .= 6
            walk._favicon .= "flame"
        }
        try stack.perform(synchronous: { transaction in
            let walk = try XCTUnwrap(transaction.fetchOne(From<Walk>().where(\._uuid == id)))
            for (name, minutes) in [("second", 20.0), ("first", 10)] {
                let photo = transaction.create(Into<WalkPhoto>())
                photo._uuid .= UUID()
                photo._localIdentifier .= name
                photo._capturedAt .= EmakiWalks.day(3, of: 330).addingTimeInterval(minutes * 60)
                photo._workout .= walk
            }
            let waypoint = transaction.create(Into<Waypoint>())
            waypoint._uuid .= UUID()
            waypoint._workout .= walk
        })
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        XCTAssertEqual(walk.photos, ["first", "second"])
        XCTAssertEqual(walk.waypoints, 1)
        XCTAssertEqual([walk.humidity, walk.windSpeed], [0.7, 6])
        XCTAssertEqual(walk.mark, .transformative)
    }

    /// Whatever the database might still hold for an archived walk, the Emaki never sees it.
    func testArchivedWalk_comesOutWithFiveNumbersOnly() async throws {
        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.circle())) { $0._favicon .= "star" }
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [id.uuidString]).first)
        XCTAssertTrue(walk.isReleased)
        XCTAssertEqual([walk.km, walk.sitMinutes, walk.talkMinutes], [4.2, 10, 15])
        XCTAssertNil(walk.line)
        XCTAssertNil(walk.latitude)
        XCTAssertNil(walk.mark)
        XCTAssertEqual(walk.climb, 0)
    }

    /// Routes take the longest to read, and never change.
    func testWalkReadBefore_keepsItsRouteAndShowsWhatIsNew() async throws {
        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.straight())) { $0._favicon .= "star" }
        var before = EmakiWalks.walk(EmakiWalks.day(3, of: 330), latitude: 12) { $0.line = EmakiWalks.loop }
        before.id = id
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [], known: [id: before]).first)
        XCTAssertEqual(walk.line, EmakiWalks.loop)
        XCTAssertEqual(walk.latitude, 12)
        XCTAssertEqual(walk.mark, .extraordinary)
        let released = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [id.uuidString], known: [id: before]).first)
        XCTAssertNil(released.line, "whatever was known, a released walk has no route")
    }

    /// What was kept belongs to the walk as it was then.
    func testWalkThatBecameAnother_isReadAnew() async throws {
        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.straight()))
        var before = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        before.line = EmakiWalks.loop
        before.end += 60
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [], known: [id: before]).first)
        XCTAssertEqual(walk.line, EmakiWalks.line)
    }

    func testEachRoute_isHandedOverAsSoonAsItIsRead() async throws {
        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.circle())), read = OSAllocatedUnfairLock(initialState: [UUID]())
        _ = try await EmakiReader.walks(in: stack, archived: []) { walk in
            XCTAssertNotNil(walk.line)
            read.withLock { $0.append(walk.id) }
        }
        XCTAssertEqual(read.withLock { $0 }, [id])
    }

    func testCancelledReading_stops() async throws {
        try save(fixes: EmakiWalks.fixes(EmakiWalks.circle()))
        let stack = try XCTUnwrap(stack)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await EmakiReader.walks(in: stack, archived: [])
        }
        do {
            _ = try await task.value
            XCTFail("kept reading")
        } catch is CancellationError {}
    }

    private func XCTUnwrapAsync<T>(_ value: @autoclosure () async throws -> T?) async throws -> T {
        let value = try await value()
        return try XCTUnwrap(value)
    }
}
