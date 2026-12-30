import XCTest
@testable import Pilgrim

final class InkAirTests: XCTestCase {
    private let height = 2174.0

    func testEachSeasonHasItsOwnAndTheTimesBetweenHaveNone() {
        XCTAssertEqual(InkAir(day: 5, isDark: false), .snow)
        XCTAssertEqual(InkAir(day: 360, isDark: true), .snow)
        XCTAssertEqual(InkAir(day: 100, isDark: false), .petals)
        XCTAssertEqual(InkAir(day: 200, isDark: false), .dragonflies)
        XCTAssertEqual(InkAir(day: 200, isDark: true), .fireflies)
        XCTAssertEqual(InkAir(day: 300, isDark: false), .leaves)
        XCTAssertNil(InkAir(day: 66, isDark: false))
        XCTAssertNil(InkAir(day: 257, isDark: true))
    }

    /// After hours, too, and wherever on the land.
    func testTheyAreAlwaysNearTheScreen() {
        for air in InkAir.allCases {
            for time in [0, 3.7, 900, 40_000.0] {
                for top in [0, 1500, 180_000.0] {
                    for index in 0..<air.count {
                        let mote = air.mote(index, at: time, top: top, height: height)
                        XCTAssertTrue((top - 41...top + height + 41).contains(mote.y), "\(air)")
                        XCTAssertTrue((0...1000).contains(mote.x))
                        XCTAssertTrue((0...1).contains(mote.alpha))
                    }
                }
            }
        }
    }

    /// The land and the air are one thing under a finger.
    func testTheyLieStillWithTheLandWhileItIsMoved() {
        for air in InkAir.allCases {
            for index in 0..<air.count {
                let before = air.mote(index, at: 12, top: 4000, height: height), after = air.mote(index, at: 12, top: 4007, height: height)
                // Whatever leaves at one end comes back at the other, where nobody sees it.
                if before.alpha > 0.02 { XCTAssertEqual(before.y, after.y, accuracy: 0.001) }
            }
        }
    }

    func testNothingJumps() {
        for air in InkAir.allCases {
            for index in 0..<air.count {
                for step in 0..<400 {
                    let time = Double(step) * 0.05, one = air.mote(index, at: time, top: 0, height: height), next = air.mote(index, at: time + 0.05, top: 0, height: height)
                    guard one.alpha > 0.05, next.alpha > 0.05, abs(one.x - next.x) < 500 else { continue }
                    // It is so fast that it is gone below and back above in one step.
                    if air == .rain, one.y > next.y { continue }
                    // Rain falls by less than its own length.
                    XCTAssertEqual(one.x, next.x, accuracy: air == .rain ? 12 : 6)
                    XCTAssertEqual(one.y, next.y, accuracy: air == .rain ? 55 : 6)
                    XCTAssertEqual(one.alpha, next.alpha, accuracy: air == .rain ? 0.45 : 0.13)
                }
            }
        }
    }

    func testLightOnlyLiesOnTheWater() {
        var walk = EmakiWalks.moon(334, count: 1)[0]
        walk.line = EmakiWalks.loop
        let painted = EmakiBook.painted(walk, at: 0, sun: 12) { _ in nil }, spots = InkGlint.spots(on: painted, x: 300, y: 900, width: 240, tilt: 0.4)
        XCTAssertGreaterThan(spots.count, 10)
        for time in stride(from: 0, to: 60, by: 0.35) {
            for number in 0..<InkGlint.count {
                let glint = InkGlint.at(time, number: number, of: spots, width: 240, seed: 12)
                XCTAssertTrue((300 - 100...300 + 100).contains(glint.x))
                XCTAssertTrue((900 - 45...900 + 45).contains(glint.y))
            }
        }
        XCTAssertEqual(InkGlint.at(3, number: 0, of: [], width: 240, seed: 1).alpha, 0)
    }

    func testItRestsWheneverNobodyLooksOrWantsIt() {
        var calm = InkCalm(isOnScreen: true, lastTouch: 100)
        XCTAssertTrue(calm.isAwake(at: 130))
        XCTAssertFalse(calm.isAwake(at: 161), "the phone was put down")
        let changes: [(inout InkCalm) -> Void] = [{ $0.isOnScreen = false }, { $0.cover(.tabSheet, true) }, { $0.cover(.openedWalk, true) }, { $0.isInFront = false }, { $0.isWalking = true }, { $0.isStill = true }, { $0.isSaving = true }]
        for change in changes {
            var other = calm
            change(&other)
            XCTAssertFalse(other.isAwake(at: 130))
        }
        calm.lastTouch = 161
        XCTAssertTrue(calm.isAwake(at: 162))
    }

    func testEachCoverIsLiftedByItsOwner() {
        var calm = InkCalm(isOnScreen: true)
        calm.cover(.openedWalk, true)
        calm.cover(.journalSheet, true)
        calm.cover(.journalSheet, false)
        XCTAssertFalse(calm.isWanted, "the walk is still open")
        calm.isOnPath = true
        XCTAssertTrue(calm.isWanted, "but only in the Journal")
        calm.cover(.pathWalk, true)
        XCTAssertFalse(calm.isWanted)
        (calm.isOnPath, calm.covers) = (false, [.pathWalk])
        XCTAssertTrue(calm.isWanted, "and one opened on Path is not in the way there")
    }

    func testTheWalkerSitsDownAfterAWhileAndGetsUpAtOnce() {
        var rest = InkRest()
        func pass(_ seconds: Double, isMoving: Bool = false, isOnPath: Bool = false) {
            for _ in 0..<Int(seconds * 20) { rest.pass(0.05, isMoving: isMoving, isOnPath: isOnPath) }
        }
        pass(3.5)
        XCTAssertEqual(rest.picture, 0)
        pass(1.5)
        XCTAssertEqual(rest.picture, InkWalker.seats)
        pass(0.25, isMoving: true)
        XCTAssertEqual(rest.picture, 0)
        pass(20, isOnPath: true)
        XCTAssertEqual(rest.picture, 0, "on Path they are about to set out")
    }

    /// It says that they can be spoken to, and once is enough.
    func testTheyLookBackOnceInAVisitBeforeTheySitDown() {
        var rest = InkRest(), looked = 0
        func pass(_ seconds: Double, isMoving: Bool = false) {
            var before = rest.isLookingBack
            for _ in 0..<Int(seconds * 20) {
                rest.pass(0.05, isMoving: isMoving, isOnPath: false)
                if rest.isLookingBack, !before {
                    looked += 1
                    XCTAssertEqual(rest.picture, 0)
                }
                before = rest.isLookingBack
            }
        }
        pass(1)
        XCTAssertEqual(looked, 0)
        // A short rest between two scrolls is one, too.
        pass(1.2)
        pass(1, isMoving: true)
        pass(2)
        pass(1, isMoving: true)
        pass(9)
        XCTAssertEqual(looked, 1)
        rest.visit()
        pass(1, isMoving: true)
        pass(9)
        XCTAssertEqual(looked, 2)
    }
}
