import CoreStore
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
