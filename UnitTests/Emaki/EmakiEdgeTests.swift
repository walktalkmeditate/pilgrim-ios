import XCTest
@testable import Pilgrim

final class EmakiEdgeTests: XCTestCase {
    func testRouteWithoutLength_stillPaints() throws {
        for route in [[[0.0, 0.0], [0.0, 0.0]], [[0.0, 0.0], [1.0, 0.0]], [[0.0, 0.0], [0.0, 1.0]]] {
            for name in ["range", "lakes", "river"] {
                var composition = try EmakiFixtures.composition(name)
                for index in composition.month.walks.indices { composition.month.walks[index].route = route }
                XCTAssertNotNil(EmakiPainter.paint(composition), "\(name) \(route)")
            }
        }
    }
}
