import XCTest
@testable import Pilgrim

final class EmakiEdgeTests: XCTestCase {
    func testRouteWithoutLength_stillPaints() throws {
        for route in [[[0.0, 0.0], [0.0, 0.0]], [[0.0, 0.0], [1.0, 0.0]], [[0.0, 0.0], [0.0, 1.0]]] {
            for name in ["range", "lakes", "river", "tree", "flock", "reeds", "snow", "meadow"] {
                var composition = try EmakiFixtures.composition(name)
                for index in composition.month.walks.indices { composition.month.walks[index].route = route }
                XCTAssertNotNil(EmakiPainter.paint(composition), "\(name) \(route)")
            }
        }
    }

    func testReturningLake_withShortRoute_stillPaints() throws {
        var composition = try EmakiFixtures.composition("lake-108")
        composition.month.walks[0].route = [[0, 0], [1, 0.5], [0.2, 0.8]]
        XCTAssertNotNil(EmakiPainter.paint(composition))
    }

    func testMeadowWithoutPhotos_paintsGrass() throws {
        var composition = try EmakiFixtures.composition("meadow")
        for index in composition.month.walks.indices { composition.month.walks[index].photos = [] }
        XCTAssertNotNil(EmakiPainter.paint(composition))
    }
}
