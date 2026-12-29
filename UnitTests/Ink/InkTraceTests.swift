import XCTest
@testable import Pilgrim

final class InkTraceTests: XCTestCase {
    private let moon = 330

    private func book(_ walks: [EmakiWalk]) -> EmakiBook {
        EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(29, of: moon))
    }

    /// Twelve plain walks, of which one is changed. The first and the tenth stand at a gate, and the second is the longest.
    private func trace(at index: Int = 4, shared: Bool = false, colors: [String: [[Double]]] = [:], _ change: (inout EmakiWalk) -> Void) -> InkTrace? {
        let walks = EmakiWalks.moon(moon, count: 12) { walk, number in
            if number == 1 { walk.km = 20 }
            if number == index { change(&walk) }
        }
        return InkTraces.all(in: book(walks), shared: shared ? [walks[index].id] : [], colors: colors)[walks[index].id]
    }

    func testAPlainWalkLeavesNothing() { XCTAssertNil(trace { _ in }) }

    func testEachThingAWalkCanLeave() {
        XCTAssertEqual(trace { $0.seekArrivals = 1 }?.kind, .stoneGate, "the first place ever found")
        XCTAssertEqual(trace { ($0.isHonor, $0.honorArrival) = (true, true) }?.kind, .stoneGate, "the first Way ever walked to its end")
        XCTAssertEqual(trace { $0.km = 30 }?.kind, .teahouse)
        XCTAssertEqual(trace { $0.mark = .transformative }?.kind, .redTree)
        XCTAssertEqual(trace { $0.mark = .extraordinary }?.kind, .goldenTree)
        XCTAssertEqual(trace { $0.mark = .peaceful }?.kind, .pines)
        XCTAssertEqual(trace(shared: true) { _ in }?.kind, .paper)
        XCTAssertEqual(trace(colors: ["a": [[200, 80, 90]]]) { $0.photos = ["a"] }, InkTrace(kind: .flowers, colors: [[200, 80, 90]]))
        XCTAssertEqual(trace { $0.waypoints = 3 }, InkTrace(kind: .stones, amount: 3))
        XCTAssertEqual(trace { $0.start = EmakiWalks.hour(23, day: 5, of: self.moon); $0.end = $0.start.addingTimeInterval(1800) }?.kind, .lantern)
    }

    func testTheFirstWalkAndEveryTenthStandAtARedGate() {
        let walks = EmakiWalks.moon(moon, count: 21), traces = InkTraces.all(in: book(walks), shared: [], colors: [:])
        XCTAssertEqual(walks.indices.filter { traces[walks[$0].id]?.kind == .redGate }, [0, 9, 19])
    }

    func testLaterFindsRaiseACairnWithOneStoneMoreForEach() {
        let walks = EmakiWalks.moon(moon, count: 6) { walk, index in walk.seekArrivals = [0, 1, 1, 2, 9, 0][index] }
        let traces = InkTraces.all(in: book(walks), shared: [], colors: [:])
        XCTAssertEqual(walks.map { traces[$0.id]?.kind }, [.redGate, .stoneGate, .cairn, .cairn, .stoneGate, nil])
        XCTAssertEqual([2, 3].map { traces[walks[$0].id]?.amount }, [3, 4])
    }

    func testASecondWayWalkedToItsEndLeavesTwoStaffs() {
        let walks = EmakiWalks.moon(moon, count: 4) { walk, index in walk.honorArrival = index == 1 || index == 3 }
        let traces = InkTraces.all(in: book(walks), shared: [], colors: [:])
        XCTAssertEqual(traces[walks[1].id]?.kind, .stoneGate)
        XCTAssertEqual(traces[walks[3].id]?.kind, .staffs)
    }

    func testThereIsOneTeahouseAndItMovesToALongerWalk() {
        var walks = EmakiWalks.moon(moon, count: 8) { walk, index in walk.km = index == 3 ? 12 : 4 }
        func teahouses() -> [Int] {
            let traces = InkTraces.all(in: book(walks), shared: [], colors: [:])
            return walks.indices.filter { traces[walks[$0].id]?.kind == .teahouse }
        }
        XCTAssertEqual(teahouses(), [3])
        walks[6].km = 13
        XCTAssertEqual(teahouses(), [6])
    }

    func testTheRarerThingWins() {
        XCTAssertEqual(trace(at: 0) { $0.mark = .peaceful }?.kind, .redGate)
        XCTAssertEqual(trace(at: 9) { $0.seekArrivals = 1 }?.kind, .stoneGate, "mystery outranks routine, as in the other Journal")
        XCTAssertEqual(trace { ($0.km, $0.mark) = (30, .peaceful) }?.kind, .teahouse)
        XCTAssertEqual(trace(shared: true) { $0.mark = .peaceful }?.kind, .pines)
        XCTAssertEqual(trace(shared: true, colors: ["a": [[1, 2, 3]]]) { $0.photos = ["a"] }?.kind, .paper)
        XCTAssertEqual(trace(colors: ["a": [[1, 2, 3]]]) { ($0.photos, $0.waypoints) = (["a"], 2) }?.kind, .flowers)
        XCTAssertEqual(trace { ($0.photos, $0.waypoints) = (["gone"], 2) }?.kind, .stones, "a photo that is gone leaves no flowers")
    }

    func testAReleasedWalkLeavesNothing() {
        XCTAssertNil(trace(at: 0, shared: true) { ($0.isReleased, $0.mark, $0.line) = (true, .peaceful, nil) })
    }

    func testWaterRemembersHowOftenAPlaceWasWalked() {
        let walks = EmakiWalks.moon(moon, count: 5) { walk, index in walk.line = index == 2 ? EmakiWalks.line : EmakiWalks.loop }
        XCTAssertEqual(book(walks).visitsSoFar, [1, 2, 1, 3, 4])
    }
}
