import XCTest
@testable import Pilgrim

/// Shapes that real walks have and made-up months did not.
final class EmakiRealRouteTests: XCTestCase {
    private func stream(_ meters: [(east: Double, north: Double)], pausedAt step: Int? = nil) throws -> [EmakiRiverPoint] {
        var month = try EmakiFixtures.composition("river").month
        month.walks[0].route = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(meters))).route
        month.walks[0].dwell = (0...160).map { $0 == step ? 2 : 1 }
        let stage = try XCTUnwrap(EmakiStage(month: month, setting: EmakiSetting(horizon: 0.3)))
        return stage.riverPoints(month.walks[0], far: 500, near: 1500, EmakiRiverShape())
    }

    func testLoopThatNearlyCloses_isALoop() throws {
        let open = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(Array(EmakiWalks.circle().prefix(108)))))
        XCTAssertTrue(EmakiMonth.Walk.isLoop(open.route))
        let outAndBack = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(back: true))))
        XCTAssertFalse(EmakiMonth.Walk.isLoop(outAndBack.route))
    }

    /// Between two ends in the same place there is no line to follow, and the stream would be dead straight.
    func testStreamOfAWalkHome_keepsItsBends() throws {
        let bowed = (0...120).map { step in
            let along = Double(step <= 60 ? step : 120 - step), side = sin(along / 60 * .pi) * 200
            return (east: along * 16, north: step <= 60 ? side : -side)
        }
        for meters in [bowed, EmakiWalks.circle()] {
            let across = try stream(meters).map(\.x)
            XCTAssertGreaterThan((across.max() ?? 0) - (across.min() ?? 0), 100)
        }
    }

    /// Halfway through a walk out and back is the far end of its stream.
    func testPauseAtTheTurn_widensTheEndOfTheStream() throws {
        let meters = EmakiWalks.straight(back: true)
        let wider = zip(try stream(meters, pausedAt: 80), try stream(meters)).map { $0.halfWidth > $1.halfWidth + 1 }
        XCTAssertGreaterThan(try XCTUnwrap(wider.firstIndex(of: true)), 150)
    }

    func testWalksInOnePlace_shareALake() throws {
        var composition = try EmakiFixtures.composition("lakes")
        let walk = composition.month.walks[0]
        composition.month.walks = (0..<3).map { index in
            var walk = walk
            walk.index = index
            walk.place = 5
            return walk
        }
        let shared = try XCTUnwrap(EmakiPainter.painting(composition))
        composition.month.walks = [walk]
        XCTAssertEqual(shared.image.dataProvider?.data as Data?, EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        let owners = Set((0..<15_000).compactMap { cell -> Int? in
            guard case .walk(let index)? = shared.owners.owner(x: Double(cell % 100) / 100 + 0.005, y: Double(cell / 100) / 150 + 0.003) else { return nil }
            return index
        })
        XCTAssertEqual(owners, [0, 1, 2])
    }

    func testTheirLake_carriesWhatAnyOfThemEarned() throws {
        var composition = try EmakiFixtures.composition("lakes")
        for index in composition.month.walks.indices { composition.month.walks[index].place = 1 }
        let plain = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
        composition.month.walks[0].mark = .transformative
        XCTAssertNotEqual(EmakiPainter.paint(composition)?.dataProvider?.data as Data?, plain)
    }

    /// Someone who always sets out from the same door has one lake for everything they earn.
    func testOneLake_showsEverythingItsWalksEarned() throws {
        for visits in [0, 20] {
            var composition = try EmakiFixtures.composition("lakes")
            for index in composition.month.walks.indices { composition.month.walks[index].place = 1 }
            (composition.month.visits, composition.month.returningWalk) = (visits, composition.month.walks.count - 1)
            var pictures = [EmakiPainter.paint(composition)?.dataProvider?.data as Data?]
            let earn: [(inout EmakiMonth) -> Void] = [
                { $0.walks[0].mark = .transformative }, { $0.walks[1].seekArrivals = 1 }, { $0.walks[2].honorArrival = true }, { $0.walks[3].mark = .peaceful }
            ]
            for add in earn {
                add(&composition.month)
                let picture = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
                XCTAssertFalse(pictures.contains(picture), "\(visits) visits, picture \(pictures.count)")
                pictures.append(picture)
            }
        }
    }
}
