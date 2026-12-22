import CoreStore
import XCTest
@testable import Pilgrim

final class EmakiWorkTests: XCTestCase {
    private final class Switch: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var asked = 0
        let offFrom, onAgainFrom: Int
        init(offFrom: Int, onAgainFrom: Int = .max) { (self.offFrom, self.onAgainFrom) = (offFrom, onAgainFrom) }
        func isWanted() -> Bool {
            lock.withLock {
                asked += 1
                return asked < offFrom || asked >= onAgainFrom
            }
        }
    }

    private func paint(_ wanted: Switch) throws -> EmakiPainting? {
        let composition = try EmakiFixtures.composition("range")
        return EmakiWork.$asking.withValue(.init { wanted.isWanted() }) { EmakiPainter.painting(composition) }
    }

    func testUnwantedPainting_isNil() throws {
        XCTAssertNil(try paint(Switch(offFrom: 1)))
        XCTAssertNotNil(try paint(Switch(offFrom: .max)))
    }

    /// A walk that begins and is called off again must not leave a picture with a hole in it.
    func testPaintingInterruptedForAMoment_isNeverShownUnfinished() throws {
        XCTAssertNil(try paint(Switch(offFrom: 5, onAgainFrom: 6)))
    }

    /// Every pass over the page asks first, so passes that no longer ask are passes that no longer happen.
    func testInterruptedPainting_skipsEverythingAfter() throws {
        let whole = Switch(offFrom: .max), cut = Switch(offFrom: 5)
        _ = try paint(whole)
        _ = try paint(cut)
        XCTAssertGreaterThan(whole.asked, 20)
        XCTAssertEqual(cut.asked, 5)
    }

    func testCancelledTask_stopsPainting() async throws {
        let composition = try EmakiFixtures.composition("range")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return EmakiPainter.painting(composition) == nil
        }
        let isNil = await task.value
        XCTAssertTrue(isNil)
    }
}
