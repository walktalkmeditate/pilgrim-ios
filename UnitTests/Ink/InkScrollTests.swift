import XCTest
@testable import Pilgrim

final class InkScrollTests: XCTestCase {
    private func numbers(_ meters: Double, _ change: (inout InkScroll.Numbers) -> Void = { _ in }) -> InkScroll.Numbers {
        var numbers = InkScroll.Numbers(meters: meters, sun: 20)
        change(&numbers)
        return numbers
    }

    private func walk(_ scroll: inout InkScroll, from: Double = 0, to: Double, by step: Double = 15, _ change: (inout InkScroll.Numbers) -> Void = { _ in }) -> [InkTile] {
        stride(from: from, through: to, by: step).map { scroll.next(numbers($0, change)) }
    }

    /// What is seen once an unexpected scene has been laid out.
    private func settled(_ scroll: inout InkScroll, _ numbers: InkScroll.Numbers) -> InkTile {
        let tile = scroll.next(numbers)
        return scroll.isWaiting ? scroll.next(numbers) : tile
    }

    // MARK: - The scroll

    func testOneSceneIsOneKilometerOrOneMile() {
        for (isImperial, unit) in [(false, 1000.0), (true, 1609.344)] {
            var scroll = InkScroll(seed: 7, isImperial: isImperial)
            let tiles = walk(&scroll, to: unit * 5 - 1)
            XCTAssertEqual(tiles.map(\.turn).max(), 4)
            XCTAssertEqual(scroll.next(numbers(unit * 5 + 1)).turn, 5)
        }
    }

    func testItBeginsAtTheHouseAndNeverShowsASceneTwiceInARow() {
        for seed in 0..<40 {
            var scroll = InkScroll(seed: seed, isImperial: false)
            var kinds: [InkTile.Kind] = [], turn = -1
            for tile in walk(&scroll, to: 20_000, by: 50) where tile.turn != turn { (turn, _) = (tile.turn, kinds.append(tile.scene.kind)) }
            XCTAssertEqual(kinds.first, .home)
            XCTAssertFalse(kinds.dropFirst().contains(.home))
            XCTAssertTrue(zip(kinds, kinds.dropFirst()).allSatisfy { $0 != $1 }, "\(kinds)")
            XCTAssertTrue(Set(kinds).isSuperset(of: [.water, .tree, .pines, .lantern]))
        }
    }

    func testWhereTheyStandIsHowMuchOfTheSceneIsWalked() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        let tiles = walk(&scroll, to: 1999)
        for (before, now) in zip(tiles, tiles.dropFirst()) where before.turn == now.turn { XCTAssertGreaterThan(now.x, before.x) }
        XCTAssertTrue(tiles.allSatisfy { (100...900).contains($0.x) })
        XCTAssertEqual(tiles.last?.x ?? 0, 890, accuracy: 15)
    }

    func testAPhoneThatWasDeafForAWhileGoesOnWhereTheWalkerIs() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        _ = scroll.next(numbers(200))
        XCTAssertEqual(scroll.next(numbers(7300)).turn, 1, "it rolls once, and not past seven scenes")
        XCTAssertEqual(scroll.next(numbers(7999)).turn, 1)
        XCTAssertEqual(scroll.next(numbers(8010)).turn, 2)
    }

    func testWhatRollsInHasLainReadyUnchanged() {
        for seed in 0..<20 {
            var scroll = InkScroll(seed: seed, isImperial: false)
            let tiles = walk(&scroll, to: 12_000, by: 30) { $0.isMeditating = (3300...3500).contains($0.meters) || (7010...7100).contains($0.meters) }
            for (before, now) in zip(tiles, tiles.dropFirst()) where now.isRolling {
                XCTAssertEqual(now.scene.kind, before.coming.kind)
                XCTAssertEqual(now.scene.visitor, before.coming.visitor)
                XCTAssertEqual(now.left?.kind, before.scene.kind)
            }
        }
    }

    func testItSaysWhereTheyCameFromAndWhenItRolls() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        var tiles = walk(&scroll, to: 2500) + [scroll.next(numbers(2500) { $0.isMeditating = true })]
        tiles.append(scroll.home())
        for (before, now) in zip(tiles, tiles.dropFirst()) {
            XCTAssertEqual(now.from, before.x)
            XCTAssertEqual(now.isRolling, now.turn != before.turn)
        }
        XCTAssertTrue(tiles.last?.isRolling ?? false)
    }

    /// A phone with its screen off leaves out updates, and then shows the newest one after one that is long gone.
    func testOnlyWhoeverSawTheSceneBeforeSeesTheNextOneRollIn() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        let tiles = walk(&scroll, to: 5500) + [scroll.home()]
        for (place, now) in tiles.enumerated() {
            for before in tiles[..<place] where before.turn != now.turn {
                let isNext = now.isRolling && before.turn == now.turn - 1
                // One that still rolled when the screen went dark is not taken for the scene it came to.
                if isNext, before.isRolling { continue }
                XCTAssertEqual(before.follows == now.follows, isNext, "\(before.turn) and then \(now.turn)")
            }
        }
    }

    // MARK: - They do what you do

    func testWhoeverMeditatesSitsByTheWaterAndGoesOnFromThere() {
        for seed in 0..<20 {
            var scroll = InkScroll(seed: seed, isImperial: false)
            _ = walk(&scroll, to: 2400)
            let seated = settled(&scroll, numbers(2400) { $0.isMeditating = true })
            XCTAssertEqual(seated.scene.kind, .water)
            XCTAssertEqual(seated.figure, .sitting)
            XCTAssertTrue((280...860).contains(seated.x), "beside the lake")
            let later = scroll.next(numbers(2400) { $0.isMeditating = true })
            XCTAssertEqual(later.turn, seated.turn, "it does not roll while they sit")
            XCTAssertGreaterThan(later.count, seated.count)
            let up = scroll.next(numbers(2415))
            XCTAssertEqual([up.scene.kind, scroll.next(numbers(2999)).scene.kind], [.water, .water])
            XCTAssertEqual(up.figure, .walking)
            XCTAssertNotEqual(scroll.next(numbers(3001)).scene.kind, .water, "never the same scene twice in a row")
        }
    }

    func testWhoeverSitsNearTheGateOrAClearingSitsStill() {
        for isHonor in [true, false] {
            var scroll = InkScroll(seed: 7, isImperial: false)
            let change = { (numbers: inout InkScroll.Numbers) in
                if isHonor {
                    numbers.honor = .init(distanceRemainingBucketMeters: 500, isOnWay: true, isArrived: false, way: nil)
                } else {
                    numbers.seek = .init(distanceBucketMeters: 500, directionHint: nil, isComplete: false)
                }
            }
            XCTAssertEqual(settled(&scroll, numbers(3100, change)).scene.kind, isHonor ? .gate : .clearing)
            let seated = (0..<5).map { _ in settled(&scroll, numbers(3100) { change(&$0); $0.isMeditating = true }) }
            XCTAssertEqual(Set(seated.map(\.turn)).count, 1)
            XCTAssertEqual(Set(seated.map(\.scene.kind)), [.water])
            XCTAssertEqual(settled(&scroll, numbers(3120, change)).scene.kind, isHonor ? .gate : .clearing, "and then they see it again")
        }
    }

    func testWhoeverSitsDownOffTheWaySitsBesideTheLakeToo() throws {
        // A walk whose second scene is the lake, where they stand at its very beginning.
        let seed = try XCTUnwrap((0..<40).first { seed in
            var scroll = InkScroll(seed: seed, isImperial: false)
            return walk(&scroll, to: 1010, by: 10).last?.scene.kind == .water
        })
        var scroll = InkScroll(seed: seed, isImperial: false)
        let lost = HonorGlanceState(distanceRemainingBucketMeters: 2000, isOnWay: false, isArrived: false, way: nil)
        XCTAssertLessThan(walk(&scroll, to: 1010, by: 10).last?.x ?? 999, 280)
        let seated = scroll.next(numbers(1010) { ($0.isMeditating, $0.honor) = (true, lost) })
        XCTAssertEqual(seated.figure, .sitting)
        XCTAssertGreaterThanOrEqual(seated.x, 280)
    }

    func testWhereTheySpokeALightStays() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        _ = walk(&scroll, to: 1200)
        XCTAssertEqual(scroll.next(numbers(1215) { $0.isSpeaking = true }).scene.lights.count, 1)
        XCTAssertEqual(scroll.next(numbers(1216) { $0.isSpeaking = true }).scene.lights.count, 1, "not one for every step")
        let last = walk(&scroll, from: 1230, to: 1980) { $0.isSpeaking = true }.last
        XCTAssertEqual(last?.scene.lights.count, 12)
        XCTAssertEqual(last?.scene.lights, last?.scene.lights.sorted())
        XCTAssertEqual(scroll.next(numbers(1990)).scene.lights.count, 12, "they stay when nobody speaks any more")
        XCTAssertEqual(scroll.next(numbers(2010)).scene.lights, [])
    }

    func testTheGateStandsInTheLastKilometerAndTheyReachIt() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        func honor(_ remaining: Int, isOnWay: Bool = true, isArrived: Bool = false) -> HonorGlanceState {
            .init(distanceRemainingBucketMeters: remaining, isOnWay: isOnWay, isArrived: isArrived, way: nil)
        }
        XCTAssertNotEqual(scroll.next(numbers(3000) { $0.honor = honor(2000) }).scene.kind, .gate)
        let far = settled(&scroll, numbers(4100) { $0.honor = honor(900) })
        XCTAssertEqual(far.scene.kind, .gate)
        let near = scroll.next(numbers(4900) { $0.honor = honor(100) }), off = scroll.next(numbers(4990) { $0.honor = honor(100, isOnWay: false) })
        XCTAssertGreaterThan(near.x, far.x)
        XCTAssertEqual(near.turn, far.turn, "a kilometer that ends meanwhile does not roll the gate away")
        XCTAssertEqual([off.x, off.figure == .standing ? 1 : 0], [near.x, 1])
        var early = InkScroll(seed: 7, isImperial: false)
        let before = early.next(numbers(1400) { $0.honor = honor(2000) }), lost = early.next(numbers(1600) { $0.honor = honor(2000, isOnWay: false) })
        XCTAssertEqual([lost.x, lost.figure == .standing ? 1 : 0], [before.x, 1], "nor do they slide on in any other scene")
        let there = scroll.next(numbers(5000) { $0.honor = honor(0, isArrived: true) })
        XCTAssertEqual(there.x, InkTile.gate)
        XCTAssertEqual(scroll.next(numbers(5300) { $0.honor = honor(0, isArrived: true) }).scene.kind, .gate)
        XCTAssertNotEqual(scroll.next(numbers(6010) { $0.honor = honor(0, isArrived: true) }).scene.kind, .gate, "whoever walks on leaves it behind")
    }

    func testTheClearingComesOutOfTheMist() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        func seek(_ bucket: Int, _ hint: SeekDirectionHint? = nil, isComplete: Bool = false) -> SeekGlanceState { .init(distanceBucketMeters: bucket, directionHint: hint, isComplete: isComplete) }
        XCTAssertNotEqual(scroll.next(numbers(1100) { $0.seek = seek(1500) }).scene.kind, .clearing)
        let mists = [900, 600, 300, 0].map { bucket in settled(&scroll, numbers(2000 - Double(bucket)) { $0.seek = seek(bucket) }) }
        XCTAssertTrue(mists.allSatisfy { $0.scene.kind == .clearing && $0.turn == mists[0].turn })
        XCTAssertEqual(mists.map(\.scene.mist), mists.map(\.scene.mist).sorted(by: >))
        XCTAssertEqual([mists[0].scene.mist, mists[3].scene.mist], [1, 0])
        var other = scroll
        XCTAssertEqual(other.next(numbers(2015) { $0.seek = seek(300, .behind) }), scroll.next(numbers(2015) { $0.seek = seek(300, .ahead) }), "it never tells a direction")
        XCTAssertNotEqual(scroll.next(numbers(2100) { $0.seek = seek(1400) }).scene.kind, .clearing, "the next clearing is far again")
    }

    // MARK: - The day, and somebody by the trail

    func testTheLightIsThatOfTheSun() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        XCTAssertEqual([40, 14, 5, -3, -9, -30].map { sun in scroll.next(numbers(100) { $0.sun = sun }).light }, [.noon, .day, .low, .dusk, .late, .night])
    }

    func testSomebodyWaitsOnceAndNeverInTheFirstScene() {
        var visitors: Set<InkTile.Visitor> = []
        for seed in 0..<60 {
            var scroll = InkScroll(seed: seed, isImperial: false), again = scroll
            let tiles = walk(&scroll, to: 9000, by: 100), turns = Set(tiles.filter { $0.scene.visitor != nil }.map(\.turn))
            XCTAssertEqual(turns.count, 1)
            XCTAssertFalse(turns.contains(0))
            visitors.formUnion(tiles.compactMap(\.scene.visitor))
            XCTAssertEqual(tiles, walk(&again, to: 9000, by: 100), "the same walk meets the same one")
        }
        XCTAssertEqual(visitors, Set(InkTile.Visitor.allCases))
    }

    // MARK: - Coming home

    func testComingHomeTheScrollRollsBackToTheHouse() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        let last = walk(&scroll, to: 3300).last!, home = scroll.home()
        XCTAssertEqual([home.scene.kind == .home, home.isBack, home.figure == .greeting, home.scene.lights.isEmpty, home.scene.visitor == nil], [true, true, true, true, true])
        XCTAssertGreaterThan(home.turn, last.turn)
        XCTAssertEqual(home.light, last.light)
    }

    func testAShortWalkComesHomeWithoutRolling() {
        var scroll = InkScroll(seed: 7, isImperial: false)
        let last = walk(&scroll, to: 400).last!, home = scroll.home()
        XCTAssertEqual(home.turn, last.turn, "they are at the house already")
        XCTAssertLessThan(home.x, last.x)
    }

    func testATileIsSmallEnoughForTheSystem() throws {
        var scroll = InkScroll(seed: 7, isImperial: true)
        let tile = walk(&scroll, to: 3000) { $0.isSpeaking = true }.max { $0.scene.lights.count < $1.scene.lights.count }!
        XCTAssertLessThan(try JSONEncoder().encode(tile).count, 500, "all of an activity's state together may have 4 KB")
        XCTAssertEqual(try JSONDecoder().decode(InkTile.self, from: JSONEncoder().encode(tile)), tile)
    }

    // MARK: - The painting

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return bytes
    }

    func testEverySceneEndsInTheSameMistOnBothSides() throws {
        for (paper, light) in [(InkPaper.light, InkHomeLight.day), (.light, .night), (.dark, .day)] {
            let sides = try InkTile.Kind.allCases.map { kind -> [Int] in
                let image = try XCTUnwrap(InkPainter.paint(InkScrollScene(kind: kind, paper: paper, light: light, dayOfYear: 300, moon: .init(lit: 0.7, isRightSide: true))))
                XCTAssertEqual([image.width, image.height], [1000, 431])
                let bytes = try pixels(image)
                // The mean of small patches, because the paper has a grain of its own.
                return [0, 990].flatMap { left in
                    stride(from: 0, to: 420, by: 20).map { top in
                        (0..<20).reduce(0) { sum, row in sum + (0..<10).reduce(0) { $0 + Int(bytes[((top + row) * 1000 + left + $1) * 4 + 1]) } } / 200
                    }
                }
            }
            for side in sides {
                XCTAssertTrue(zip(side, sides[0]).allSatisfy { abs($0 - $1) <= 6 }, "\(paper) \(light): \(side) and \(sides[0])")
                XCTAssertTrue(zip(side.prefix(21), side.suffix(21)).allSatisfy { abs($0 - $1) <= 6 }, "the sky, too, goes on where it ends: \(side)")
            }
        }
    }

    func testTheWalkerStandsOnTheTrail() {
        for kind in InkTile.Kind.allCases {
            XCTAssertEqual(InkTile.trail(at: 60, kind == .home ? .tree : kind), InkTile.trail(at: 940, kind), accuracy: 6, "one scene goes over into the next")
        }
        XCTAssertLessThan(InkTile.trail(at: 210, .home), 320, "the door is a little higher than the trail")
    }

    // MARK: - Made-up walks that both phones must turn into the same scroll

    private struct Walk: Codable {
        struct Step: Codable {
            var meters, sun: Double
            var isMeditating = false, isSpeaking = false, isOnWay = true, isArrived = false, isFound = false
            var toClearing, toEnd: Int?
            var tile: InkTile?
        }

        var name: String, seed: Int, isImperial: Bool, steps: [Step]
        var home: InkTile?
    }

    private var walks: [Walk] {
        func steps(_ to: Double, by step: Double, _ change: (inout Walk.Step) -> Void = { _ in }) -> [Walk.Step] {
            stride(from: 0, through: to, by: step).map { meters in
                var one = Walk.Step(meters: meters, sun: 30 - meters / 200)
                change(&one)
                return one
            }
        }
        return [
            Walk(name: "wander, sitting and speaking", seed: 1_798_000_000, isImperial: false, steps: steps(6200, by: 40) {
                $0.isMeditating = (2100...2300).contains($0.meters)
                $0.isSpeaking = (3300...3900).contains($0.meters)
            }),
            Walk(name: "miles, deaf for a while", seed: 41, isImperial: true, steps: steps(9000, by: 70).filter { !(3000...5600).contains($0.meters) }),
            Walk(name: "honor, off the way once, and on after the end", seed: 77, isImperial: false, steps: steps(5600, by: 50) {
                $0.toEnd = max(0, Int((4200 - $0.meters) / 100) * 100)
                $0.isOnWay = !(3700...3850).contains($0.meters) && !(1500...1700).contains($0.meters)
                $0.isArrived = $0.meters >= 4200
                $0.isMeditating = (3900...4000).contains($0.meters)
            }),
            Walk(name: "seek, two clearings", seed: 1_798_600_123, isImperial: false, steps: steps(5000, by: 45) {
                $0.isMeditating = (3300...3500).contains($0.meters)
                let left = $0.meters < 1600 ? 1600 - $0.meters : max(0, 3900 - $0.meters)
                ($0.toClearing, $0.isFound) = (min(2000, Int(left / 100) * 100), $0.meters >= 3900)
            })
        ].map { walk in
            var walk = walk, scroll = InkScroll(seed: walk.seed, isImperial: walk.isImperial)
            walk.steps = walk.steps.map { step in
                var step = step
                step.tile = scroll.next(.init(
                    meters: step.meters, isMeditating: step.isMeditating, isSpeaking: step.isSpeaking,
                    seek: step.toClearing.map { .init(distanceBucketMeters: $0, directionHint: nil, isComplete: step.isFound) },
                    honor: step.toEnd.map { .init(distanceRemainingBucketMeters: $0, isOnWay: step.isOnWay, isArrived: step.isArrived, way: nil) }, sun: step.sun))
                return step
            }
            walk.home = scroll.home()
            return walk
        }
    }

    /// `TEST_RUNNER_INK_WRITE=1` writes the file anew. The Android app has a copy of it and the same test.
    func testMadeUpWalksMakeTheScrollThatIsWrittenDown() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/Ink/scroll.json"), encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        if ProcessInfo.processInfo.environment["INK_WRITE"] != nil { try encoder.encode(walks).write(to: url) }
        let written = try JSONDecoder().decode([Walk].self, from: Data(contentsOf: url))
        for (walk, before) in zip(walks, written) {
            XCTAssertEqual(walk.steps.count, before.steps.count)
            for (step, then) in zip(walk.steps, before.steps) { XCTAssertEqual(step.tile, then.tile, "\(walk.name) at \(step.meters)") }
            XCTAssertEqual(walk.home, before.home)
        }
        XCTAssertEqual(written.count, 4)
    }
}
