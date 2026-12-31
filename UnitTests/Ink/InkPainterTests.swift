import XCTest
@testable import Pilgrim

final class InkPainterTests: XCTestCase {
    private let moon = 330

    private func land() -> InkLand {
        let walks = (0..<3).flatMap { index in
            EmakiWalks.moon(moon - index, count: 6 - index) { walk, number in
                walk.line = number % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line
                walk.km = Double(number) * 2
            }
        }
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: moon)))
    }

    /// The rows on both sides of an edge must be as alike as any two neighbors inside a page.
    func testNothingShowsWhereTwoPagesMeet() throws {
        let land = land()
        XCTAssertGreaterThan(land.pageCount, 2)
        for paper in [InkPaper.light, .dark] {
            for number in 1..<land.pageCount {
                let upper = try Rows(XCTUnwrap(InkPainter.paint(land.page(number, on: paper))))
                let lower = try Rows(XCTUnwrap(InkPainter.paint(land.page(number - 1, on: paper))))
                let edge = upper.difference(1499, to: lower, 0), inside = (1380..<1499).map { upper.difference($0, to: upper, $0 + 1) }.max() ?? 0
                XCTAssertLessThanOrEqual(edge, inside * 1.1 + 0.1, "\(paper) page \(number)")
            }
        }
    }

    /// Years, rare moons and the house, laid across an edge.
    func testTimeAndRareMoonsHaveNoEdgeEither() throws {
        let land = land()
        for paper in [InkPaper.light, .dark] {
            for rule in [EmakiRule.blueMoon, .eclipse, nil] {
                func page(_ number: Int) -> InkPage {
                    var page = land.page(number, on: paper)
                    if let rule { page.rares = [.init(rule: rule, foot: InkPage.height - 700, top: InkPage.height + 60)] }
                    (page.years, page.turns) = (1, [InkPage.height + 90])
                    page.door = .init(x: 400, up: InkPage.height - 60, dayOfYear: 100)
                    (page.trailFrom, page.trailTo) = (InkPage.height - 50, InkPage.height + 1600)
                    return page
                }
                let upper = try Rows(XCTUnwrap(InkPainter.paint(page(1)))), lower = try Rows(XCTUnwrap(InkPainter.paint(page(0))))
                let inside = (1380..<1499).map { upper.difference($0, to: upper, $0 + 1) } + (0..<40).map { lower.difference($0, to: lower, $0 + 1) }
                XCTAssertLessThanOrEqual(upper.difference(1499, to: lower, 0), (inside.max() ?? 0) * 1.1 + 0.1, "\(String(describing: rule)) on \(paper)")
            }
        }
    }

    /// Moonlight reaches beyond the moon's own sky, onto a page that has none of it.
    func testMoonlightHasNoEdgeEither() throws {
        let lands = (1...28).map { count in
            InkLand(EmakiBook(
                EmakiWalks.moon(moon - 1, count: count) + EmakiWalks.moon(moon, count: 4), ledger: EmakiLedger(), wishes: EmakiWishes(),
                now: EmakiWalks.day(28, of: moon)))
        }
        let land = try XCTUnwrap(lands.first { (1..<160).contains(InkPage.height - $0.moons[0].top.truncatingRemainder(dividingBy: InkPage.height)) })
        let number = Int(land.moons[0].top / InkPage.height)
        let above = try Rows(XCTUnwrap(InkPainter.paint(land.page(number + 1, on: .dark))))
        let below = try Rows(XCTUnwrap(InkPainter.paint(land.page(number, on: .dark))))
        let inside = (1380..<1499).map { above.difference($0, to: above, $0 + 1) }.max() ?? 0
        XCTAssertLessThanOrEqual(above.difference(1499, to: below, 0), inside * 1.1 + 0.1)
    }

    /// The light of a solstice falls far, and over the edge of a page.
    func testTheLightOfASolsticeHasNoEdgeEither() throws {
        for paper in InkPaper.allCases {
            for turning in [SeasonalMarker.springEquinox, .summerSolstice, .autumnEquinox, .winterSolstice] {
                func page(_ number: Int, _ hasSun: Bool = true) -> InkPage {
                    var page = InkPage(number: number, paper: paper, skies: [], hills: [], waters: [], passes: [], trailFrom: 0, trailTo: 0, dots: [])
                    if hasSun { page.suns = [.init(turning: turning, x: 1000, up: InkPage.height + 30, reach: InkPage.height - 40)] }
                    return page
                }
                let upper = try Rows(XCTUnwrap(InkPainter.paint(page(1)))), lower = try Rows(XCTUnwrap(InkPainter.paint(page(0))))
                let bare = try Rows(XCTUnwrap(InkPainter.paint(page(1, false))))
                XCTAssertGreaterThan(upper.difference(1470, to: bare, 1470), 2, "\(turning) shines on \(paper)")
                if paper == .constellation { continue } // Every page has its own stars.
                let inside = (1380..<1499).map { upper.difference($0, to: upper, $0 + 1) } + (0..<40).map { lower.difference($0, to: lower, $0 + 1) }
                XCTAssertLessThanOrEqual(upper.difference(1499, to: lower, 0), (inside.max() ?? 0) * 1.1 + 0.1, "\(turning) on \(paper)")
            }
        }
    }

    /// Everything a walk can leave, set down again and again until some of it lies on an edge.
    func testWhatWalksLeftHasNoEdgeEither() throws {
        let colors: [[Double]] = [[200, 80, 90], [250, 220, 60]]
        for paper in [InkPaper.light, .dark] {
            for (index, kind) in InkTrace.Kind.allCases.enumerated() {
                func page(_ number: Int) -> InkPage {
                    var page = InkPage(number: number, paper: paper, skies: [], hills: [], waters: [], passes: [], trailFrom: 0, trailTo: 0, dots: [])
                    page.marks = [InkPage.Mark(
                        x: 850, base: InkPage.height - 60, height: 150, trace: InkTrace(kind: kind, amount: 4, colors: colors), dayOfYear: 200, seed: index)]
                    page.birds = [InkPage.Birds(x: 300, up: InkPage.height, minutes: index.isMultiple(of: 2) ? 12 : 60, seed: index)]
                    return page
                }
                let upper = try Rows(XCTUnwrap(InkPainter.paint(page(1)))), lower = try Rows(XCTUnwrap(InkPainter.paint(page(0))))
                let empty = try Rows(XCTUnwrap(InkPainter.paint(InkPage(
                    number: 0, paper: paper, skies: [], hills: [], waters: [], passes: [], trailFrom: 0, trailTo: 0, dots: []))))
                XCTAssertGreaterThan(lower.difference(46, to: empty, 46), 0.3, "\(kind) is painted")
                let edge = upper.difference(1499, to: lower, 0)
                let inside = (1380..<1499).map { upper.difference($0, to: upper, $0 + 1) } + (0..<40).map { lower.difference($0, to: lower, $0 + 1) }
                XCTAssertLessThanOrEqual(edge, (inside.max() ?? 0) * 1.1 + 0.1, "\(kind) on \(paper)")
            }
        }
    }

    /// Two sheets that both show a thing must show the same thing, or it would tear where pages meet.
    func testASheetPaintsTheSameWhereverItBegins() throws {
        let route = try XCTUnwrap(EmakiWalks.loop).route
        let walk = EmakiMonth.Walk(
            index: 0, km: 9, climb: 0, sitMinutes: 0, talkMinutes: 0, photos: [], condition: .clear, windSpeed: 0, sunElevation: 12, dwell: [],
            route: route, profile: nil, mark: nil, seekArrivals: 0, honorArrival: false, waypoints: 0)
        var things: [(name: String, paint: (EmakiStage, Double) -> Void)] = [1, 7, 12, 42, 77, 108].map { visits in
            ("lake after \(visits) visits", { stage, y in
                let lake = stage.paintReturningLake(walk, x: 500, y: y, width: 270, tilt: 0.5, visits: visits)
                stage.paintMoon(in: lake, scale: 0.4)
            })
        }
        for (index, kind) in InkTrace.Kind.allCases.enumerated() {
            let trace = InkTrace(kind: kind, amount: 4, colors: [[200, 80, 90], [250, 220, 60]])
            let mark = InkPage.Mark(x: 500, base: 0, height: 150, trace: trace, dayOfYear: 200, seed: index)
            things.append(("\(kind)", { $0.paint(mark, y: $1, on: InkPainter.paper, isNight: index.isMultiple(of: 2)) }))
        }
        things.append(("birds", { $0.paintBirds(minutes: 12, x: 500, y: $1, scale: 0.2, EmakiRandom(3)) }))
        things.append(("a flock", { $0.paintMurmur(minutes: 60, x: 500, y: $1, scale: 0, EmakiRandom(3)) }))
        for thing in things {
            // The second sheet begins just above the middle of it, and shows only its lower part.
            func sheet(from top: Double) throws -> EmakiCanvas {
                let stage = try XCTUnwrap(InkPainter.stage())
                (stage.canvas.isWindow, stage.canvas.top, stage.canvas.paper) = (true, top, InkPainter.paper)
                stage.canvas.fill(InkPainter.paper)
                thing.paint(stage, 700 - top)
                return stage.canvas
            }
            let whole = try sheet(from: 0), half = try sheet(from: 670)
            let start = 670 * EmakiCanvas.width * 3
            // Ten pixels in a row, because single ones on the edge of a stroke may differ.
            let worst = (0..<40_000).map { run in
                (run * 30..<run * 30 + 30).reduce(Float(0)) { $0 + abs(whole.pixels[start + $1] - half.pixels[$1]) } / 30
            }.max() ?? 0
            XCTAssertLessThan(worst, 0.03, thing.name)
        }
    }

    func testTheSamePageIsAlwaysTheSamePicture() throws {
        let page = land().page(1, on: .light)
        let one = try Rows(XCTUnwrap(InkPainter.paint(page))), two = try Rows(XCTUnwrap(InkPainter.paint(page)))
        XCTAssertEqual(one.bytes, two.bytes)
    }

    func testTheDarkPapersAreDarker() throws {
        let land = land()
        let means = try InkPaper.allCases.map { try Rows(XCTUnwrap(InkPainter.paint(land.page(1, on: $0)))).mean }
        XCTAssertGreaterThan(means[0], 200)
        XCTAssertLessThan(means[1], 110)
        XCTAssertLessThan(means[2], 90)
    }

    private struct Rows {
        let bytes: Data
        init(_ image: CGImage) throws { bytes = try XCTUnwrap(image.dataProvider?.data) as Data }
        /// Of the green channel alone.
        var mean: Double { stride(from: 1, to: bytes.count, by: 40).reduce(0.0) { $0 + Double(bytes[$1]) } / Double(bytes.count / 40) }
        func difference(_ row: Int, to other: Rows, _ otherRow: Int) -> Double {
            (0..<4000).reduce(0.0) { $0 + abs(Double(bytes[row * 4000 + $1]) - Double(other.bytes[otherRow * 4000 + $1])) } / 3000
        }
    }
}
