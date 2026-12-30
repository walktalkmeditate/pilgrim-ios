import XCTest
@testable import Pilgrim

final class InkStrollTests: XCTestCase {
    func testTheHatComesOffWhileTheyAreHeldAndGoesBackOn() {
        var greeting = InkGreeting(), understood = 0
        XCTAssertEqual(greeting.picture, 0)
        for _ in 0..<60 { if greeting.pass(0.02, isHeld: true) { understood += 1 } }
        XCTAssertEqual(understood, 1, "one tap, however long they are held")
        XCTAssertEqual(greeting.picture, InkWalker.greetings)
        for _ in 0..<60 { _ = greeting.pass(0.02, isHeld: false) }
        XCTAssertEqual(greeting.amount, 0)
        for _ in 0..<5 { _ = greeting.pass(0.02, isHeld: true) }
        XCTAssertFalse(greeting.isUnderstood, "a short touch is not enough")
    }

    func testTheyWalkEvenlyAndSlowDownToListenAndComeToAnEnd() {
        var stroll = InkStroll(), gone = 0.0
        for _ in 0..<600 { gone += stroll.step(1 / 60, isListening: false) }
        XCTAssertEqual(stroll.speed, InkStroll.pace, accuracy: 0.1)
        XCTAssertEqual(gone, InkStroll.pace * 10, accuracy: InkStroll.pace, "slower only at the beginning")
        for _ in 0..<600 { _ = stroll.step(1 / 60, isListening: true) }
        XCTAssertEqual(stroll.speed, InkStroll.listening, accuracy: 0.1)
        XCTAssertFalse(stroll.isOver)
        for _ in 0..<1800 { _ = stroll.step(1, isListening: false) }
        XCTAssertTrue(stroll.isOver)
    }

    func testTheyStopToListenOnlyWhereSomethingWasSaid() {
        let walks = EmakiWalks.moon(330, count: 6) { walk, index in
            (walk.line, walk.talkMinutes, walk.isReleased) = (EmakiWalks.loop, index % 2 == 0 ? 4 : 0, index == 4)
        }
        let land = InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: 330))), places = land.places
        XCTAssertEqual(InkStroll.said(at: places[2].up + 20, on: land)?.walk.id, places[2].walk.id)
        XCTAssertNil(InkStroll.said(at: places[3].up + 20, on: land))
        XCTAssertNil(InkStroll.said(at: places[4].up, on: land), "archived")
        XCTAssertNil(InkStroll.said(at: places[2].up + 140, on: land), "not there yet")
        XCTAssertEqual(InkStroll.older(than: places[3].up, on: land)?.walk.id, places[2].walk.id)
        XCTAssertNil(InkStroll.older(than: places[0].up, on: land))
    }

    func testWhatIsHeardIsNeverLongAndNeedsNoSound() throws {
        let long: InkVoices.Recording = ("a.m4a", 2500, " The hills. "), silent: InkVoices.Recording = ("gone.m4a", 30, nil)
        let heard = try XCTUnwrap(InkPassing([silent, long], isHeard: true) { $0 == "a.m4a" })
        XCTAssertEqual(heard.path, "a.m4a")
        XCTAssertEqual(heard.words, "The hills.")
        XCTAssertEqual(heard.seconds, InkPassing.longest)
        let read = try XCTUnwrap(InkPassing([long], isHeard: false) { _ in true })
        XCTAssertNil(read.path, "with Sounds off there are only the words")
        XCTAssertLessThan(read.seconds, 3)
        XCTAssertNil(InkPassing([silent], isHeard: true) { _ in false })
        XCTAssertNil(InkPassing([("b.m4a", 9, nil)], isHeard: false) { _ in true })
    }

    func testTheGreetingIsPaintedOnEveryPaper() throws {
        for paper in InkPaper.allCases {
            let frames = try XCTUnwrap(InkWalker.paintGreeting(on: paper, isNight: false))
            XCTAssertEqual(frames.count, InkWalker.greetings)
            XCTAssertEqual(frames.first?.width, Int(InkWalker.frame.width))
        }
    }
}
