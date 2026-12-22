import XCTest
@testable import Pilgrim

final class EmakiOwnerMapTests: XCTestCase {
    private func owners(_ name: String) throws -> (map: EmakiOwnerMap, month: EmakiMonth) {
        let composition = try EmakiFixtures.composition(name)
        return (try XCTUnwrap(EmakiPainter.painting(composition)).owners, composition.month)
    }

    private func everyOwner(_ map: EmakiOwnerMap) -> [EmakiOwner] {
        (0..<150).flatMap { y in (0..<100).compactMap { x in map.owner(x: (Double(x) + 0.5) / 100, y: (Double(y) + 0.5) / 150) } }
    }

    func testEveryLake_leadsToItsWalk() throws {
        let (map, month) = try owners("lakes")
        let found = everyOwner(map)
        for walk in month.walks { XCTAssertTrue(found.contains(.walk(walk.index)), "walk \(walk.index)") }
    }

    func testReleasedRidges_leadToReleasedWalks() throws {
        let (map, month) = try owners("released-only")
        let found = everyOwner(map)
        XCTAssertFalse(found.isEmpty)
        for owner in found {
            guard case .released(let index) = owner else { return XCTFail("\(owner)") }
            XCTAssertTrue(month.released.indices.contains(index))
        }
    }

    func testVisitor_leadsToTheWalkItCameFor() throws {
        var composition = try EmakiFixtures.composition("visitor-crane")
        func cells() throws -> Int { everyOwner(try XCTUnwrap(EmakiPainter.painting(composition)).owners).count { $0 == .walk(1) } }
        let without = try cells()
        composition.month.visitorWalk = 1
        XCTAssertGreaterThan(try cells(), without + 10)
    }

    func testEmptySky_belongsToNobody() throws {
        XCTAssertNil(try owners("no-walks").map.owner(x: 0.5, y: 0.1))
    }

    func testOutsideThePage_isNobody() throws {
        let map = try owners("lakes").map
        XCTAssertNil(map.owner(x: -0.1, y: 0.5))
        XCTAssertNil(map.owner(x: 1, y: 1))
    }

    func testEveryWalk_canBeFoundInEveryScene() throws {
        for scene in EmakiSceneKind.allCases {
            let (map, month) = try owners(scene.rawValue)
            let found = everyOwner(map)
            for walk in month.walks { XCTAssertTrue(found.contains(.walk(walk.index)), "\(scene) walk \(walk.index)") }
        }
    }

    /// Out and back along the same road is the most ordinary walk there is.
    func testWalkThatIsNotALoop_stillHoldsWater() throws {
        var composition = try EmakiFixtures.composition("tree")
        let out = (0...90).map { [Double($0) / 90 * 40, sin(Double($0) / 14) * 3] }
        composition.month.walks[0].route = out + out.dropLast().reversed()
        let owners = try XCTUnwrap(EmakiPainter.painting(composition)).owners
        let water = (128..<150).flatMap { y in (0..<100).filter { x in
            owners.owner(x: (Double(x) + 0.5) / 100, y: (Double(y) + 0.5) / 150) == .walk(0)
        } }
        XCTAssertGreaterThan(water.count, 80)
    }

    func testBusyMoon_everyWalkCanStillBeFound() throws {
        // Mountains hide one another, so High range has no place for everyone.
        for scene in EmakiSceneKind.allCases where scene != .range {
            for count in [12, 30] {
                var composition = try EmakiFixtures.composition(scene.rawValue)
                let walks = composition.month.walks
                composition.month.walks = (0..<count).map { index in
                    var walk = walks[index % walks.count]
                    walk.index = index
                    return walk
                }
                let found = everyOwner(try XCTUnwrap(EmakiPainter.painting(composition)).owners)
                let missing = (0..<count).filter { !found.contains(.walk($0)) }
                XCTAssertEqual(missing, [], "\(scene) with \(count) walks")
            }
        }
    }
}
