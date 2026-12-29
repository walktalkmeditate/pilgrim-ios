import XCTest
@testable import Pilgrim

final class InkBranchTests: XCTestCase {
    private func run(_ sway: inout InkSway, seconds: Double, scrolling perSecond: Double = 0) {
        for _ in 0..<Int(seconds * 60) {
            sway.push(perSecond / 60)
            sway.step(1 / 60)
        }
    }

    // MARK: - Movement

    func testItHangsStillUntilSomethingMovesIt() {
        var sway = InkSway()
        run(&sway, seconds: 1)
        XCTAssertTrue(sway.isStill)
        XCTAssertEqual(sway.swing, 0)
    }

    func testAFastScrollMovesItMoreThanASlowOne() {
        var slow = InkSway(), fast = InkSway()
        run(&slow, seconds: 0.4, scrolling: 500)
        run(&fast, seconds: 0.4, scrolling: 6000)
        XCTAssertGreaterThan(slow.swing, 0)
        XCTAssertGreaterThan(fast.swing, slow.swing * 2)
        XCTAssertGreaterThan(fast.bend, slow.bend * 2)
    }

    func testItMovesWithTheHand() {
        var down = InkSway(), up = InkSway()
        run(&down, seconds: 0.3, scrolling: 2000)
        run(&up, seconds: 0.3, scrolling: -2000)
        XCTAssertGreaterThan(down.bend, 0)
        XCTAssertEqual(up.bend, -down.bend, accuracy: 1e-9)
    }

    func testAfterTheScrollItRocksBothWaysAndComesToRest() {
        var sway = InkSway()
        run(&sway, seconds: 0.5, scrolling: 5000)
        var swings: [Double] = []
        for _ in 0..<120 {
            sway.step(1 / 60)
            swings.append(sway.swing)
        }
        XCTAssertLessThan(swings.min() ?? 0, -0.01, "it swings past the middle")
        run(&sway, seconds: 12)
        XCTAssertTrue(sway.isStill, "or it would keep the phone awake for nothing")
    }

    func testNoScrollThrowsItAround() {
        var sway = InkSway()
        for second in 0..<20 {
            run(&sway, seconds: 0.35, scrolling: second.isMultiple(of: 2) ? 60_000 : -60_000)
            XCTAssertLessThan(abs(sway.swing), 0.62)
            XCTAssertLessThan(abs(sway.bend), 0.16)
        }
    }

    /// After a pause the first frame can be very late.
    func testALateFrameDoesNoHarm() {
        var sway = InkSway()
        sway.push(4000)
        sway.step(5)
        XCTAssertLessThan(abs(sway.swing), 0.62)
        XCTAssertTrue(sway.swing.isFinite)
    }

    func testABreezeIsSmall() {
        var sway = InkSway(), most = 0.0
        sway.breeze()
        for _ in 0..<240 {
            sway.step(1 / 60)
            most = max(most, abs(sway.swing))
        }
        XCTAssertGreaterThan(most, 0.02)
        XCTAssertLessThan(most, 0.12)
    }

    // MARK: - Room for words

    func testItStaysWhereItIsWhenItCoversNoWords() {
        XCTAssertEqual(InkBranch.lift(over: []), 0)
        XCTAssertEqual(InkBranch.lift(over: [0...40, 900...940]), 0)
    }

    func testItRisesJustAboveTheWordsItWouldCover() throws {
        let words = InkBranch.leaves.lowerBound + 20...InkBranch.leaves.lowerBound + 60
        let lift = try XCTUnwrap(InkBranch.lift(over: [words]))
        XCTAssertGreaterThan(InkBranch.leaves.lowerBound + lift, words.upperBound)
        XCTAssertLessThan(InkBranch.leaves.lowerBound + lift, words.upperBound + 30)
    }

    func testItDipsWhereThatIsTheShorterWay() throws {
        let lift = try XCTUnwrap(InkBranch.lift(over: [InkBranch.leaves.upperBound - 20...InkBranch.leaves.upperBound + 25]))
        XCTAssertLessThan(lift, -20)
        XCTAssertGreaterThan(lift, -45)
    }

    func testWhereNoHeightIsFreeItSaysSo() {
        let words = stride(from: 200.0, to: 900, by: 90).map { $0...$0 + 40 }
        XCTAssertNil(InkBranch.lift(over: words))
    }

    // MARK: - Seasons

    func testItFollowsTheSeasonsOfBothHalvesOfTheWorld() {
        func season(_ month: Int, south: Bool = false) -> InkBranch.Season {
            InkBranch.Season(on: DateComponents(calendar: .current, year: 2026, month: month, day: 15).date!, isSouthern: south)
        }
        XCTAssertEqual([1, 4, 7, 10, 12].map { season($0) }, [.winter, .spring, .summer, .autumn, .winter])
        XCTAssertEqual([1, 4, 7, 10, 12].map { season($0, south: true) }, [.summer, .autumn, .winter, .spring, .summer])
    }

    func testEachSeasonHasItsOwnBranchAndLeavesTheLandInView() throws {
        var pictures: Set<Data> = []
        for season in InkBranch.Season.allCases {
            let image = try XCTUnwrap(InkBranch.paint(season, isNight: false)), data = try XCTUnwrap(image.dataProvider?.data) as Data
            pictures.insert(data)
            let clear = stride(from: 3, to: data.count, by: 4).count { data[$0] == 0 }
            XCTAssertGreaterThan(Double(clear), Double(data.count / 4) * 0.4, "\(season)")
            XCTAssertLessThan(Double(clear), Double(data.count / 4) * 0.95, "\(season)")
        }
        XCTAssertEqual(pictures.count, 4)
    }

    /// `leaves` is what words are kept clear of, so nothing may be painted beyond it.
    func testTheLeavesAreWhereTheyAreSaidToBe() throws {
        for season in InkBranch.Season.allCases {
            let image = try XCTUnwrap(InkBranch.paint(season, isNight: false)), data = try XCTUnwrap(image.dataProvider?.data) as Data
            let rows = (0..<image.height).filter { row in (0..<image.width).contains { data[(row * image.width + $0) * 4 + 3] > 40 } }
            let top = EmakiCanvas.h - (InkBranch.frame.y0 + Double(rows.first ?? 0)), bottom = EmakiCanvas.h - (InkBranch.frame.y0 + Double(rows.last ?? 0))
            XCTAssertLessThanOrEqual(top, InkBranch.leaves.upperBound, "\(season)")
            XCTAssertGreaterThanOrEqual(bottom, InkBranch.leaves.lowerBound, "\(season)")
            XCTAssertGreaterThan(top, InkBranch.leaves.upperBound - 40, "\(season)")
        }
    }
}
