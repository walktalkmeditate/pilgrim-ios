import XCTest
@testable import Pilgrim

/// A finished painting keeps a seat for every walk it was made from. One that is archived leaves its own seat empty.
final class EmakiSeatTests: XCTestCase {
    /// The scene as it was finished, and again without one of its walks.
    private func finished(_ scene: EmakiSceneKind, archiving gone: Int) throws -> (before: EmakiComposition, after: EmakiComposition) {
        var before = try EmakiFixtures.composition(scene.rawValue)
        let count = before.month.walks.count
        (before.month.seats, before.month.places) = (count, count)
        for index in 0..<count { (before.month.walks[index].seat, before.month.walks[index].place) = (index, index) }
        var after = before
        let walk = after.month.walks.remove(at: gone)
        for index in after.month.walks.indices { after.month.walks[index].index = index }
        after.month.released.append(.init(km: walk.km, sunElevation: walk.sunElevation))
        return (before, after)
    }

    private func cells(_ composition: EmakiComposition) throws -> [EmakiOwner?] {
        let owners = try XCTUnwrap(EmakiPainter.painting(composition)).owners
        return (0..<EmakiOwnerMap.rows).flatMap { row in (0..<EmakiOwnerMap.columns).map { owners.owner(column: $0, row: row) } }
    }

    func testArchivedWalk_takesOnlyItsOwnLakeOrLantern() throws {
        for scene in [EmakiSceneKind.lakes, .lanterns] {
            let gone = 3, both = try finished(scene, archiving: gone)
            let before = try cells(both.before), after = try cells(both.after)
            for index in both.before.month.walks.indices where index != gone {
                let mine = before.indices.filter { before[$0] == .walk(index) }, still = EmakiOwner.walk(index > gone ? index - 1 : index)
                XCTAssertFalse(mine.isEmpty)
                XCTAssertTrue(mine.allSatisfy { after[$0] == still }, "\(scene) walk \(index) moved")
            }
        }
    }

    /// Measured: at most 7 % of the page. Before each walk had its seat it was up to 39 %.
    func testArchivedWalk_leavesTheRestOfThePageAlone() throws {
        for scene in EmakiSceneKind.allCases where scene != .tree {
            let both = try finished(scene, archiving: 3)
            let before = try XCTUnwrap(EmakiPainter.paint(both.before)?.dataProvider?.data) as Data
            let after = try XCTUnwrap(EmakiPainter.paint(both.after)?.dataProvider?.data) as Data
            let changed = stride(from: 0, to: before.count, by: 4).count { abs(Int(before[$0]) - Int(after[$0])) > 12 }
            XCTAssertLessThan(Double(changed) / Double(before.count / 4), 0.1, "\(scene)")
        }
    }

    func testPhotoThatGoes_takesOnlyItsOwnFlowers() throws {
        let composition = try EmakiFixtures.composition("meadow")
        var fewer = composition
        let gone = try XCTUnwrap(composition.month.walks.first { !$0.photos.isEmpty }).index
        fewer.month.walks[gone].photos = []
        let before = try cells(composition), after = try cells(fewer)
        let others = before.indices.filter { before[$0] != after[$0] && before[$0] != .walk(gone) }
        XCTAssertLessThan(others.count, 60, "of \(before.count) cells")
    }
}
