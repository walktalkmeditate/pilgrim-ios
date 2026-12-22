import XCTest
@testable import Pilgrim

final class EmakiMonthTests: XCTestCase {
    func testEveryFixture_decodes() throws {
        let names = try EmakiFixtures.names()
        XCTAssertEqual(names.count, 77)
        for name in names {
            let month = try EmakiFixtures.composition(name).month
            for walk in month.walks {
                XCTAssertEqual(walk.dwell.count, 161, name)
                XCTAssertGreaterThanOrEqual(walk.route.count, 2, name)
            }
        }
    }

    func testEveryScene_hasAFixture() throws {
        let painted = Set(try EmakiFixtures.names().map { try EmakiFixtures.composition($0).scene })
        XCTAssertEqual(painted, Set(EmakiSceneKind.allCases))
    }

    func testCaseChanges_reachTheWalk() throws {
        XCTAssertEqual(try EmakiFixtures.composition("river-red-gold").month.walks[0].mark, .transformative)
        XCTAssertEqual(try EmakiFixtures.composition("visitor-owl").month.visitor, .owl)
    }
}
