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

    func testOneWalkAndSixtyWalks_paintInEveryScene() throws {
        for scene in EmakiSceneKind.allCases {
            var composition = try EmakiFixtures.composition(scene.rawValue)
            let walks = composition.month.walks
            composition.month.walks = [walks[0]]
            XCTAssertNotNil(EmakiPainter.paint(composition), "\(scene) with one walk")
            composition.month.walks = (0..<60).map { index in
                var walk = walks[index % walks.count]
                walk.index = index
                return walk
            }
            XCTAssertNotNil(EmakiPainter.paint(composition), "\(scene) with sixty walks")
        }
    }

    func testExtremeValues_paint() throws {
        for (sun, day, temperature, humidity) in [(90.0, 1.0, 48.0, 100.0), (-40, 366, -35, 0)] {
            var composition = try EmakiFixtures.composition("lakes")
            composition.month.sunElevation = sun
            composition.month.dayOfYear = day
            composition.month.temperature = temperature
            composition.month.humidity = humidity
            XCTAssertNotNil(EmakiPainter.paint(composition))
        }
    }

    func testTwoPaintingsAtOnce_matchOneAtATime() throws {
        let composition = try EmakiFixtures.composition("river")
        let alone = try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        let lock = NSLock()
        var results: [Data?] = []
        DispatchQueue.concurrentPerform(iterations: 2) { _ in
            let data = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
            lock.withLock { results.append(data) }
        }
        XCTAssertEqual(results, [alone, alone])
    }
}
