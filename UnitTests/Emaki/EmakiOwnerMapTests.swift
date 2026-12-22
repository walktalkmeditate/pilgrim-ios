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
}
