import XCTest
@testable import Pilgrim

final class EmakiAccentTests: XCTestCase {
    private func month(_ name: String, _ change: (inout EmakiMonth) -> Void) throws -> EmakiMonth {
        var month = try EmakiFixtures.composition(name).month
        change(&month)
        return month
    }

    private func full(_ month: inout EmakiMonth) {
        month.visitor = .owl
        month.meteors = true
        month.walks[0].mark = .transformative
        month.walks[1].mark = .extraordinary
        month.walks[2].seekArrivals = 1
        month.walks[2].honorArrival = true
        month.walks[3].talkMinutes = 50
    }

    func testRarestThree_stay() throws {
        let due = EmakiAccent.due(in: try month("lakes", full), scene: .lakes)
        XCTAssertEqual(due, Set(EmakiAccent.allCases))
        let seen: [EmakiAccent: Int] = [.visitor: 5, .gold: 1, .redTree: 4, .blossom: 6, .gate: 0, .flock: 9, .meteors: 2]
        XCTAssertEqual(EmakiAccent.kept(due, seen: seen), [.gate, .gold, .meteors])
    }

    func testAccentsLeftOut_areGoneFromTheMonth() throws {
        let month = try month("lakes", full).without([.visitor, .redTree, .blossom, .flock])
        XCTAssertEqual(EmakiAccent.due(in: month, scene: .lakes), [.gold, .gate, .meteors])
        XCTAssertEqual(month.walks[3].talkMinutes, 30, "still a few birds")
    }

    func testWhatASceneIsMadeOf_doesNotCount() throws {
        XCTAssertFalse(EmakiAccent.due(in: try month("flock") { _ in }, scene: .flock).contains(.flock))
        XCTAssertFalse(EmakiAccent.due(in: try month("gates") { $0.walks[0].honorArrival = true }, scene: .gates).contains(.gate))
    }

    func testPeacefulWalk_isNoAccent() throws {
        XCTAssertEqual(EmakiAccent.due(in: try month("lakes") { $0.walks[0].mark = .peaceful }, scene: .lakes), [])
    }
}
