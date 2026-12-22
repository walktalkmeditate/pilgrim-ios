import XCTest
@testable import Pilgrim

final class EmakiEdgeTests: XCTestCase {
    func testRouteWithoutLength_stillPaints() throws {
        for route in [[], [[0.0, 0.0]], [[0.0, 0.0], [0.0, 0.0]], [[0.0, 0.0], [1.0, 0.0]], [[0.0, 0.0], [0.0, 1.0]]] {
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

    /// Core Graphics smooths edges a little differently when several sheets are drawn on at once.
    func testPaintingsAtOnce_matchOneAtATime() throws {
        let composition = try EmakiFixtures.composition("rain")
        let alone = try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        let lock = NSLock()
        var results: [Data?] = []
        DispatchQueue.concurrentPerform(iterations: 4) { _ in
            let data = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
            lock.withLock { results.append(data) }
        }
        XCTAssertEqual(results, [alone, alone, alone, alone])
    }

    func testVeryLongRoute_paintsLikeItsShortVersion() throws {
        var composition = try EmakiFixtures.composition("tree")
        let short = composition.month.walks[0].route
        let alone = try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        // Thirty points for every one, so every thirtieth is where it was.
        var long: [[Double]] = []
        for (a, b) in zip(short, short.dropFirst()) {
            for step in 0..<30 {
                let share = Double(step) / 30, x: Double = a[0] + (b[0] - a[0]) * share, y: Double = a[1] + (b[1] - a[1]) * share
                long.append([x, y])
            }
        }
        composition.month.walks[0].route = long + [short[short.count - 1]]
        XCTAssertEqual(try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?), alone)
    }

    func testVeryLongPause_widensTheRiverNoMoreThanAShortOne() throws {
        func painting(lingering: Double) throws -> Data {
            var composition = try EmakiFixtures.composition("river")
            for index in composition.month.walks.indices { composition.month.walks[index].dwell[80] = lingering }
            return try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        }
        let longest = try painting(lingering: 2)
        XCTAssertEqual(try painting(lingering: 40), longest)
        XCTAssertNotEqual(try painting(lingering: 1), longest)
    }

    func testValuesThatAreNotNumbers_paintNothing() throws {
        let breaks: [(String, (inout EmakiMonth) -> Void)] = [
            ("sun", { $0.sunElevation = .nan }), ("day", { $0.dayOfYear = .infinity }), ("temperature", { $0.temperature = .nan }),
            ("humidity", { $0.humidity = .nan }), ("turning color", { $0.turningPigment = [1] }),
            ("km", { $0.walks[0].km = .nan }), ("climb", { $0.walks[0].climb = .nan }), ("sitting", { $0.walks[0].sitMinutes = .nan }),
            ("talking", { $0.walks[0].talkMinutes = -5 }), ("wind", { $0.walks[0].windSpeed = .nan }),
            ("walk's sun", { $0.walks[0].sunElevation = .nan }), ("photo", { $0.walks[0].photos = [[[255, 0]]] }),
            ("dwell", { $0.walks[0].dwell[80] = .infinity }), ("route", { $0.walks[0].route[3] = [.nan, 0] }),
            ("route point", { $0.walks[0].route[3] = [1] }), ("profile", { $0.walks[0].profile = [.nan] }),
            ("walk number", { $0.walks[0].index = 40_000 }), ("negative walk number", { $0.walks[0].index = -1 }),
            ("moon number", { $0.id = .max }), ("released", { $0.released = [.init(km: .nan, sunElevation: 0)] })
        ]
        for (name, breakIt) in breaks {
            var composition = try EmakiFixtures.composition("range")
            breakIt(&composition.month)
            XCTAssertNil(EmakiPainter.paint(composition), name)
        }
    }
}
