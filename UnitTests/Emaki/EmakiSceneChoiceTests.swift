import XCTest
@testable import Pilgrim

final class EmakiSceneChoiceTests: XCTestCase {
    private func amounts(_ walks: [EmakiWalk]) -> EmakiAmounts { EmakiAmounts(walks, suns: EmakiAlmanac.sunHeights(walks)) }

    private func scene(_ count: Int, _ change: @escaping (inout EmakiWalk, Int) -> Void) -> EmakiSceneKind {
        amounts(EmakiWalks.moon(330, count: count, change)).scene(after: [], last: [])
    }

    func testEachScene_comesFromItsOwnWalks() {
        XCTAssertEqual(scene(5) { walk, _ in walk.climb = 200 }, .range)
        XCTAssertEqual(scene(5) { walk, _ in walk.line = EmakiWalks.loop }, .lakes)
        XCTAssertEqual(scene(5) { walk, _ in walk.line = EmakiWalks.line }, .river)
        XCTAssertEqual(scene(5) { walk, _ in walk.start -= 43_200; walk.end -= 43_200 }, .lanterns)
        XCTAssertEqual(scene(1) { _, _ in }, .tree)
        XCTAssertEqual(scene(5) { walk, _ in walk.sitMinutes = 20 }, .still)
        XCTAssertEqual(scene(5) { walk, _ in walk.condition = .wind }, .reeds)
        XCTAssertEqual(scene(5) { walk, _ in walk.condition = .heavyRain }, .rain)
        XCTAssertEqual(scene(5) { walk, _ in walk.condition = .snow }, .snow)
        XCTAssertEqual(scene(5) { walk, _ in walk.photos = ["a", "b"] }, .meadow)
        XCTAssertEqual(scene(5) { walk, _ in walk.isHonor = true }, .gates)
        XCTAssertEqual(scene(5) { walk, _ in walk.talkMinutes = 40 }, .flock)
    }

    func testManyReleasedWalks_raiseTheRange() {
        XCTAssertEqual(scene(28) { walk, _ in walk.isReleased = true }, .range)
    }

    /// Their minutes survive, but nothing in those two scenes could be painted from them.
    func testReleasedTalkAndSitting_doNotCallAFlockOrStillWater() {
        let scene = scene(6) { walk, index in
            walk.isReleased = index > 0
            walk.talkMinutes = index > 0 ? 60 : 0
            walk.sitMinutes = index > 0 ? 60 : 0
        }
        XCTAssertEqual(scene, .tree)
    }

    func testNothingUnusual_isTheTree() {
        XCTAssertEqual(scene(12) { _, _ in }, .tree)
        XCTAssertEqual(amounts([]).scene(after: [], last: [.tree]), .tree)
    }

    func testLastScene_neverComesTwice() {
        let walks = EmakiWalks.moon(330, count: 5) { walk, _ in
            walk.line = EmakiWalks.loop
            walk.talkMinutes = 15
        }
        XCTAssertEqual(amounts(walks).scene(after: [], last: []), .lakes)
        XCTAssertEqual(amounts(walks).scene(after: [], last: [.lakes]), .flock)
    }

    /// Ten walks with photos every month make photos ordinary, and one month of rain special.
    func testScene_isWhatIsUnusualForThisWalker() {
        let usual = amounts(EmakiWalks.moon(329, count: 5) { walk, _ in walk.photos = ["a", "b", "c", "d"] })
        let month = amounts(EmakiWalks.moon(330, count: 5) { walk, index in
            walk.photos = ["a", "b", "c", "d"]
            if index < 3 { walk.condition = .lightRain }
        })
        XCTAssertEqual(month.scene(after: [], last: []), .meadow)
        XCTAssertEqual(month.scene(after: Array(repeating: usual, count: 6), last: []), .rain)
    }
}
