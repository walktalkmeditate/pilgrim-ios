import XCTest
@testable import Pilgrim

@MainActor
final class WalkIntentTests: XCTestCase {
    func testItIsTakenOnceAndNotLongAfterwards() {
        let now = Date()
        XCTAssertFalse(WalkIntent.take(now: now), "nobody asked")
        WalkIntent.asked = now
        XCTAssertTrue(WalkIntent.take(now: now.addingTimeInterval(5)), "the app may need a moment to start")
        XCTAssertFalse(WalkIntent.take(now: now), "one touch opens one walk")
        WalkIntent.asked = now
        XCTAssertFalse(WalkIntent.take(now: now.addingTimeInterval(90)), "whoever was in the first setup has forgotten it by now")
        XCTAssertNil(WalkIntent.asked)
    }
}
