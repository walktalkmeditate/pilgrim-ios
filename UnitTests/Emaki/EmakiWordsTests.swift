import XCTest
@testable import Pilgrim

final class EmakiWordsTests: XCTestCase {
    private func words(_ name: String, _ change: (inout EmakiMonth) -> Void = { _ in }) throws -> String {
        var composition = try EmakiFixtures.composition(name)
        composition.month.id = 329
        composition.month.rule = nil
        composition.month.visitor = nil
        composition.month.visits = 0
        change(&composition.month)
        return EmakiWords.description(of: composition)
    }

    func testDescription_saysWhatIsInThePainting() throws {
        let name = EmakiWords.name(of: 329)
        XCTAssertEqual(try words("lanterns") { $0.walks = [$0.walks[0]]; $0.released = [] }, "\(name). A night of lanterns. One walk.")
        XCTAssertEqual(
            try words("lakes") {
                $0.walks = Array(repeating: $0.walks[0], count: 20)
                $0.released = [.init(km: 1, sunElevation: 0)]
                $0.visitor = .owl
                ($0.visits, $0.returningWalk) = (9, 0)
            },
            "\(name). Lake country. Twenty-one walks. A lake you keep returning to. An owl has come.")
        XCTAssertEqual(try words("lakes") { $0.walks = []; $0.released = []; $0.rule = .noWalks }, "\(name). Bare paper and a moon. No walks.")
    }

    func testReturningLake_isSpokenOnlyWhereItIsPainted() throws {
        for (scene, visits) in [("lanterns", 9), ("river", 9), ("lakes", 2)] {
            XCTAssertFalse(try words(scene) { ($0.visits, $0.returningWalk) = (visits, 0) }.contains("returning"), scene)
        }
        XCTAssertTrue(try words("tree") { ($0.visits, $0.returningWalk) = (3, 0) }.contains("returning"))
    }

    func testRareMoons_areSpoken() throws {
        XCTAssertTrue(try words("range") { $0.rule = .eclipse }.contains("for the eclipse"))
        XCTAssertTrue(try words("range") { $0.rule = .blueMoon }.contains("for the blue moon"))
    }

    func testDistance_followsTheWalkersUnit() {
        XCTAssertEqual(EmakiWords.distance(4.2, in: .kilometers), "4.2 km")
        XCTAssertEqual(EmakiWords.distance(4.2, in: .miles), "2.6 mi")
    }

    func testAVeryShortDistance_isNotNothing() {
        XCTAssertEqual(EmakiWords.distance(0.059, in: .miles), "194 ft")
        XCTAssertEqual(EmakiWords.distance(0.059, in: .kilometers), "59 m")
        XCTAssertEqual(EmakiWords.distance(0, in: .kilometers), "0 m")
        XCTAssertEqual(EmakiWords.distance(0.1, in: .kilometers), "0.1 km")
        XCTAssertEqual(EmakiWords.distance(0.17, in: .miles), "0.1 mi")
    }

    func testCounts() { XCTAssertEqual([0, 1, 21].map(EmakiWords.count), ["no walks", "one walk", "21 walks"]) }
}
