# Emaki 1 of 3: the brush

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Swift code that paints every approved Emaki scene from plain values, checked against 77 reference pictures and timed on a real iPhone.

**Architecture:** `EmakiMonth` holds plain values for one moon. `EmakiStage` prepares the sheet, sky and pigments. Each scene is a function that paints onto the stage from back to front using shared strokes. `EmakiPainter` picks the scene and returns an image. Nothing here reads the database, the network, dates or locations.

**Tech Stack:** Swift 5, Core Graphics, Dispatch, XCTest. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-21-emaki-design.md`

**Reference:** `docs/superpowers/reference/emaki/` is the approved prototype, trimmed and formatted. It is the source for every drawing function below.

## The three plans

| Plan | Delivers | Written |
|---|---|---|
| **1. The brush** (this one) | A month of values in, a painting out. Speed known | Now |
| 2. The month | Real walks to values: scene choice, lake matching, visitor, accents | After plan 1's speed check |
| 3. The scroll | Caching, purging, the summary card, the Goshuin page, sharing, accessibility | After plan 2 |

The brush comes before the month, unlike the spec's first order of work, because speed on an older phone is the one thing that could change the design.

## Already proven

The code printed in tasks 1 to 4 is not a sketch. It was compiled and run on a Mac against the fixtures:

| Check | Result |
|---|---|
| Noise, chance, season and sky pigments against `probes.json` | Largest difference 1.1e-16 |
| Moon with no walks, 1000 × 1500 | 0 pixels differ |
| Mountains of 24 released walks, 1000 × 1500 | 0 pixels differ |
| 60 pines drawn with Core Graphics, at 100 × 150 | 0.12% average difference |
| Time for each of those pictures, optimized, on that Mac | 0.08 to 0.19 s |
| The same, unoptimized, as tests run | 0.5 to 0.8 s |

Not yet known: time and memory on an iPhone, and how closely the stroke-heavy scenes match.

## Global Constraints

- Canvas 1000 × 1500. The working buffer is about 18 MB and is freed after each painting.
- Under 2 seconds a painting on an iPhone SE (3rd generation).
- One painting at a time, off the main thread.
- The same values paint the same picture. All chance comes from `EmakiRandom`.
- No database migration, no network, no new dependencies, iOS 18 and later.
- No timers and no repeating animation.
- Fixtures and pictures use made-up walks only. No real walk enters this repository.
- American English. Comments explain why. SwiftLint passes: function bodies under 100 lines (warning at 60), complexity under 25, files under 1000 lines.
- Every new Swift file is registered with `ruby scripts/xcode-add.rb`, and `project.pbxproj` is committed with it.
- TestFlight builds only on the owner's explicit word.

## Review Focus

1. **A route that is a single point, or runs perfectly straight.** `river` and `lake` divide by the route's length and width. A person who paused at a trailhead should get a painting, not a crash. Pinned in tasks 5, 6 and 7.
2. **A month with one walk, or sixty.** Every scene indexes walks by position. Pinned in task 12.
3. **A meadow month whose photos are gone.** The palette is empty and the reference indexes into it. Expect grasses and no flowers. Pinned in task 10.
4. **Values outside their usual range:** sun at 90°, −40°, day 366, 100% humidity. Expect a normal painting. Pinned in task 12.
5. **Two paintings at once,** which the app avoids but a preview or test may do. Shared noise and paper are read-only. Pinned in task 12.

## Translation rules

The reference is JavaScript. These differences have caused wrong pictures or would crash:

| JavaScript | Swift |
|---|---|
| `r()` | Call in exactly the same order and number. Swift also evaluates left to right. A skipped draw moves everything after it |
| `x \| 0` | `Int(x)`. Both cut toward zero, but `Int(.nan)` and `Int(.infinity)` **crash** where JavaScript gives 0. Guard divisions first |
| `Math.round(x)` | `Int((x + 0.5).rounded(.down))` |
| `for (Y = a \| 0; Y < b; Y++)` with fractional `b` | `a..<Int(b.rounded(.up))`, after checking that the range is not empty |
| `array.sort(...)` | JavaScript keeps ties in order. Break ties by original index |
| `Math.max(...[])` | JavaScript gives −∞. Swift gives nil |
| `p.spec.paper`, `p.m.paper` | One value: `stage.canvas.paper` |
| `p.spec.pig`, `pig2`, `water`, `leaf` | `stage.ground.land`, `foot`, `water`, `leaf` |
| `g.globalAlpha`, `lineWidth`, `lineCap` | `brush.setAlpha`, `setLineWidth`, `setLineCap`. All three **persist** in both languages, so a stroke that sets no cap keeps the last one |
| `g.fill()` then `g.stroke()` on one path | Core Graphics clears the path. Add the path again |
| `g.ellipse(x, y, rx, ry, turn, ...)` | `stage.ellipse(...)` from task 5 |
| `const wash = (p, pig, f)` | Split long number expressions into typed `let`s. The compiler times out on them in CI |

Pixel loops run through `canvas.rows`, which works on several rows at once. A row may touch only its own pixels and must never call `r()`. Loops that read other rows (`mirror`, still water) copy the source first, as the reference does.

---

### Task 1: Numbers and pigments

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiMath.swift`, `Pilgrim/Models/Emaki/EmakiPalette.swift`
- Create: `UnitTests/Emaki/EmakiFixtures.swift`
- Test: `UnitTests/Emaki/EmakiPaletteTests.swift`

**Interfaces:**
- Consumes: `UnitTests/Fixtures/Emaki/probes.json`
- Produces: `EmakiPigment`, `EmakiMath.clamp/smoothstep/mix`, `EmakiRandom(_ seed: Int)` called as `r()`, `EmakiNoise.shared(x, y)`, `EmakiNoise.shared.fractal(x, y, octaves)`, `EmakiGround.on(day:)`, `EmakiLight.at(sun:)`, `EmakiInk.clean(_:_:)`, `EmakiInk.matching(red:green:blue:)`

- [ ] **Step 1: Write the fixtures helper and the failing test**

`UnitTests/Emaki/EmakiFixtures.swift`:

```swift
import Foundation
@testable import Pilgrim

/// Read from the source tree through `#filePath`, like `PilgrimageFixtures`,
/// because `scripts/xcode-add.rb` registers sources and not resources.
enum EmakiFixtures {
    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Emaki", isDirectory: true)
    }

    static func probes() throws -> [String: [[String: Any]]] {
        let data = try Data(contentsOf: directory.appendingPathComponent("probes.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] ?? [:]
    }
}
```

`UnitTests/Emaki/EmakiPaletteTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiPaletteTests: XCTestCase {
    private var probes: [String: [[String: Any]]] = [:]

    override func setUpWithError() throws { probes = try EmakiFixtures.probes() }

    private func rows(_ name: String) throws -> [[String: Any]] {
        let found = try XCTUnwrap(probes[name])
        XCTAssertFalse(found.isEmpty)
        return found
    }

    private func number(_ row: [String: Any], _ key: String) throws -> Double { try XCTUnwrap(row[key] as? Double) }

    private func assertPigment(_ actual: EmakiPigment, _ row: [String: Any], _ key: String, line: UInt = #line) throws {
        let expected = try XCTUnwrap(row[key] as? [Double])
        for channel in 0..<3 { XCTAssertEqual(actual[channel], expected[channel], accuracy: 1e-12, key, line: line) }
    }

    func testChance_repeatsTheReferenceStream() throws {
        for row in try rows("rng") {
            let r = EmakiRandom(try XCTUnwrap(row["seed"] as? Int))
            for value in try XCTUnwrap(row["values"] as? [Double]) { XCTAssertEqual(r(), value) }
        }
    }

    func testNoise_matchesTheReference() throws {
        for row in try rows("noise") {
            XCTAssertEqual(EmakiNoise.shared(try number(row, "x"), try number(row, "y")), try number(row, "value"), accuracy: 1e-12)
        }
        for row in try rows("fbm") {
            let octaves = try XCTUnwrap(row["octaves"] as? Int)
            let value = EmakiNoise.shared.fractal(try number(row, "x"), try number(row, "y"), octaves)
            XCTAssertEqual(value, try number(row, "value"), accuracy: 1e-12)
        }
    }

    func testGround_followsTheYear() throws {
        for row in try rows("year") {
            let ground = EmakiGround.on(day: try number(row, "day"))
            try assertPigment(ground.land, row, "pig")
            try assertPigment(ground.foot, row, "pig2")
            try assertPigment(ground.water, row, "water")
            try assertPigment(ground.leaf, row, "leaf")
            try assertPigment(ground.air, row, "air")
            try assertPigment(ground.high, row, "high")
        }
    }

    func testLight_followsTheSun() throws {
        for row in try rows("sky") {
            let light = EmakiLight.at(sun: try number(row, "sun"))
            try assertPigment(light.high, row, "top")
            try assertPigment(light.low, row, "low")
            XCTAssertEqual(light.density, try number(row, "d"), accuracy: 1e-12)
            XCTAssertEqual(light.reach, try number(row, "h"), accuracy: 1e-12)
            XCTAssertEqual(light.glow, try number(row, "d2"), accuracy: 1e-12)
            XCTAssertEqual(light.stars, try number(row, "dust"), accuracy: 1e-12)
        }
    }

    func testPhotoColors_becomePigments() throws {
        for row in try rows("pigment") {
            let rgb = try XCTUnwrap(row["rgb"] as? [Double])
            try assertPigment(EmakiInk.matching(red: rgb[0], green: rgb[1], blue: rgb[2]), row, "value")
        }
    }
}
```

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiFixtures.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPaletteTests.swift
```

- [ ] **Step 2: Run it and see it fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPaletteTests
```

Expected: FAIL to build, "cannot find 'EmakiPigment' in scope".

- [ ] **Step 3: Write `EmakiMath.swift`**

```swift
import Foundation

/// Paper = 1. A pigment says how strongly each channel is absorbed, so
/// washes darken one another the way ink does: paper * exp(-density * pigment).
typealias EmakiPigment = SIMD3<Double>

enum EmakiMath {
    @inline(__always)
    static func clamp(_ x: Double, _ low: Double = 0, _ high: Double = 1) -> Double {
        x < low ? low : (x > high ? high : x)
    }

    @inline(__always)
    static func smoothstep(_ from: Double, _ to: Double, _ x: Double) -> Double {
        let t = clamp((x - from) / (to - from))
        return t * t * (3 - 2 * t)
    }

    @inline(__always)
    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    @inline(__always)
    static func mix(_ a: EmakiPigment, _ b: EmakiPigment, _ t: Double) -> EmakiPigment { a + (b - a) * t }

    /// The seed is truncated toward zero to 32 bits, as the reference does.
    static func seed(_ x: Double) -> Int { Int(x.truncatingRemainder(dividingBy: 4_294_967_296)) }
}

/// Mulberry32. A class, because a scene hands one stream of chance to many
/// helpers and each must continue where the last one stopped.
final class EmakiRandom {
    private var state: UInt32

    init(_ seed: Int) { state = UInt32(truncatingIfNeeded: seed) }

    func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    func callAsFunction() -> Double { next() }
}

/// Value noise on a fixed 256 x 256 lattice. Immutable once built, so bands
/// of one painting can read it from several threads.
struct EmakiNoise {
    static let shared = EmakiNoise()
    private let lattice: UnsafeMutablePointer<Float>

    private init() {
        lattice = .allocate(capacity: 65_536)
        let random = EmakiRandom(7)
        for index in 0..<65_536 { lattice[index] = Float(random.next()) }
    }

    @inline(__always)
    func cell(_ index: Int) -> Double { Double(lattice[index & 65_535]) }

    @inline(__always)
    func callAsFunction(_ x: Double, _ y: Double) -> Double {
        let left = x.rounded(.down), top = y.rounded(.down)
        let column = Int(left), row = Int(top)
        var fx = x - left, fy = y - top
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        let a = column & 255, b = (column + 1) & 255
        let c = (row & 255) << 8, d = ((row + 1) & 255) << 8
        let upper = Double(lattice[a + c]) * (1 - fx) + Double(lattice[b + c]) * fx
        let lower = Double(lattice[a + d]) * (1 - fx) + Double(lattice[b + d]) * fx
        return upper * (1 - fy) + lower * fy
    }

    @inline(__always)
    func fractal(_ startX: Double, _ startY: Double, _ octaves: Int = 4) -> Double {
        var x = startX, y = startY, sum = 0.0, amplitude = 0.5, total = 0.0, octave = 0
        while octave < octaves {
            sum += amplitude * self(x, y)
            total += amplitude
            amplitude *= 0.5
            x = x * 2.03 + 17.1
            y = y * 2.01 + 5.3
            octave += 1
        }
        return sum / total
    }
}
```

- [ ] **Step 4: Write `EmakiPalette.swift`**

```swift
import Foundation

extension SIMD3 where Scalar == Double {
    static let sumi = EmakiPigment(1.0, 0.97, 0.9)
    static let indigo = EmakiPigment(1.35, 0.88, 0.5)
    static let rust = EmakiPigment(0.3, 0.92, 1.35)
    static let moss = EmakiPigment(0.98, 0.58, 1.05)
    static let rose = EmakiPigment(0.1, 0.72, 0.46)
    static let ochre = EmakiPigment(0.16, 0.48, 1.25)
    static let slate = EmakiPigment(1.12, 0.92, 0.7)
    static let plum = EmakiPigment(0.7, 1.05, 0.62)
    static let mizu = EmakiPigment(1.05, 0.42, 0.36)
    static let matsu = EmakiPigment(1.12, 0.58, 0.86)

    func blended(_ other: EmakiPigment, _ amount: Double) -> EmakiPigment { EmakiMath.mix(self, other, amount) }
}

/// The pigments the time of year grinds for land, water and air.
struct EmakiGround {
    var land, foot, water, leaf, air, high: EmakiPigment

    static let winter = EmakiGround(
        land: .indigo.blended(.sumi, 0.15), foot: .slate, water: .indigo, leaf: .indigo, air: .plum, high: .indigo)
    static let spring = EmakiGround(
        land: .sumi.blended(.moss, 0.45), foot: .moss, water: .mizu, leaf: .sumi.blended(.moss, 0.4), air: .rose, high: .mizu)
    static let summer = EmakiGround(
        land: .matsu.blended(.sumi, 0.22), foot: .mizu.blended(.moss, 0.5), water: .mizu.blended(.indigo, 0.4),
        leaf: .matsu.blended(.sumi, 0.3), air: .ochre.blended(.rust, 0.25), high: .indigo.blended(.mizu, 0.45))
    static let fall = EmakiGround(
        land: .indigo.blended(.sumi, 0.25), foot: .rust, water: .indigo.blended(.slate, 0.4),
        leaf: .sumi.blended(.rust, 0.3), air: .rust.blended(.rose, 0.3), high: .slate.blended(.indigo, 0.5))

    private static let year: [(Double, EmakiGround)] = [
        (-15, winter), (40, winter), (105, spring), (150, spring), (185, summer),
        (235, summer), (285, fall), (318, fall), (350, winter), (400, winter)
    ]

    /// `day` is the northern day of the year; southern walks arrive already shifted.
    static func on(day: Double) -> EmakiGround {
        let (a, b, t) = EmakiKeys.between(year, day)
        return EmakiGround(
            land: a.land.blended(b.land, t), foot: a.foot.blended(b.foot, t), water: a.water.blended(b.water, t),
            leaf: a.leaf.blended(b.leaf, t), air: a.air.blended(b.air, t), high: a.high.blended(b.high, t))
    }
}

/// The sky at the sun's true height while walking.
struct EmakiLight {
    var high, low: EmakiPigment
    var density, reach, glow, stars: Double

    private static let heights: [(Double, EmakiLight)] = [
        (-24, EmakiLight(high: .indigo, low: .plum, density: 1.95, reach: 0.66, glow: 0.1, stars: 1)),
        (-13, EmakiLight(high: .indigo, low: .plum, density: 1.55, reach: 0.6, glow: 0.38, stars: 0.75)),
        (-6, EmakiLight(high: .indigo.blended(.plum, 0.25), low: .rose.blended(.plum, 0.25), density: 1.02, reach: 0.5, glow: 0.52, stars: 0.2)),
        (-1, EmakiLight(high: .slate, low: .rose.blended(.rust, 0.35), density: 0.6, reach: 0.42, glow: 0.62, stars: 0)),
        (5, EmakiLight(high: .slate.blended(.mizu, 0.4), low: .rust.blended(.ochre, 0.55), density: 0.44, reach: 0.38, glow: 0.56, stars: 0)),
        (14, EmakiLight(high: .mizu.blended(.indigo, 0.4), low: .ochre, density: 0.46, reach: 0.38, glow: 0.42, stars: 0)),
        (40, EmakiLight(high: .indigo.blended(.mizu, 0.5), low: .ochre, density: 0.62, reach: 0.42, glow: 0.14, stars: 0)),
        (80, EmakiLight(high: .indigo.blended(.mizu, 0.4), low: .mizu, density: 0.72, reach: 0.44, glow: 0.1, stars: 0))
    ]

    static func at(sun: Double) -> EmakiLight {
        let (a, b, t) = EmakiKeys.between(heights, sun)
        return EmakiLight(
            high: a.high.blended(b.high, t), low: a.low.blended(b.low, t), density: EmakiMath.mix(a.density, b.density, t),
            reach: EmakiMath.mix(a.reach, b.reach, t), glow: EmakiMath.mix(a.glow, b.glow, t), stars: EmakiMath.mix(a.stars, b.stars, t))
    }
}

enum EmakiKeys {
    static func between<Value>(_ keys: [(Double, Value)], _ x: Double) -> (Value, Value, Double) {
        var index = 0
        while index < keys.count - 2, x > keys[index + 1].0 { index += 1 }
        let (from, a) = keys[index], (to, b) = keys[index + 1]
        return (a, b, EmakiMath.clamp((x - from) / (to - from)))
    }
}

enum EmakiInk {
    /// Takes the gray out of a mixed pigment so it stays luminous when washed on.
    static func clean(_ pigment: EmakiPigment, _ keep: Double = 0.7) -> EmakiPigment {
        let raised = pigment - pigment.min() * keep
        let peak = raised.max() == 0 ? 1 : raised.max()
        var result = raised / peak * 1.05
        for channel in 0..<3 { result[channel] = EmakiMath.clamp(result[channel], 0.04, 1.3) }
        return result
    }

    /// The pigment that would leave this photo color on paper. Channels are 0...255.
    static func matching(red: Double, green: Double, blue: Double) -> EmakiPigment {
        func absorbed(_ value: Double, _ paper: Double) -> Double { -log(EmakiMath.clamp(value / paper, 0.06, 0.97)) }
        let raw = EmakiPigment(absorbed(red, 245), absorbed(green, 238), absorbed(blue, 226))
        return clean(raw / raw.max(), 0.8)
    }
}
```

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiMath.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPalette.swift
```

- [ ] **Step 5: Run the test again.** Same command. Expected: 5 tests PASS.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): add the noise, chance and pigments every painting uses"
```

### Task 2: The month as plain values

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiMonth.swift`
- Modify: `UnitTests/Emaki/EmakiFixtures.swift`
- Test: `UnitTests/Emaki/EmakiMonthTests.swift`

**Interfaces:**
- Consumes: `UnitTests/Fixtures/Emaki/fixtures.json`
- Produces: `EmakiMonth`, `EmakiMonth.Walk`, `EmakiMonth.Released`, `EmakiComposition(scene:month:)`, the small enums, and `EmakiFixtures.composition(_ name: String) throws -> EmakiComposition`, `EmakiFixtures.names() throws -> [String]`

A fixture case is a named month with some values changed. The helper applies those changes to the JSON before decoding.

- [ ] **Step 1: Write the failing test.** Add to `EmakiFixtures`:

```swift
    private static func file() throws -> [String: Any] {
        let data = try Data(contentsOf: directory.appendingPathComponent("fixtures.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private static func cases() throws -> [[String: Any]] { try file()["cases"] as? [[String: Any]] ?? [] }

    static func names() throws -> [String] { try cases().compactMap { $0["name"] as? String } }

    static func composition(_ name: String) throws -> EmakiComposition {
        struct Missing: Error { let name: String }
        let months = try file()["months"] as? [String: [String: Any]] ?? [:]
        guard let entry = try cases().first(where: { $0["name"] as? String == name }),
              let key = entry["month"] as? String, var month = months[key] else { throw Missing(name: name) }
        month.merge(entry["set"] as? [String: Any] ?? [:]) { _, new in new }
        var walks = month["walks"] as? [[String: Any]] ?? []
        for (index, changes) in entry["walks"] as? [String: [String: Any]] ?? [:] {
            guard let index = Int(index), walks.indices.contains(index) else { throw Missing(name: name) }
            walks[index].merge(changes) { _, new in new }
        }
        month["walks"] = walks
        let data = try JSONSerialization.data(withJSONObject: ["scene": entry["scene"] ?? "", "month": month])
        return try JSONDecoder().decode(EmakiComposition.self, from: data)
    }
```

`UnitTests/Emaki/EmakiMonthTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiMonthTests: XCTestCase {
    func testEveryFixture_decodes() throws {
        let names = try EmakiFixtures.names()
        XCTAssertEqual(names.count, 77)
        for name in names {
            let month = try EmakiFixtures.composition(name).month
            for walk in month.walks {
                XCTAssertEqual(walk.dwell.count, 161, name)
                XCTAssertGreaterThanOrEqual(walk.route.count, 2, name)
            }
        }
    }

    func testEveryScene_hasAFixture() throws {
        let painted = Set(try EmakiFixtures.names().map { try EmakiFixtures.composition($0).scene })
        XCTAssertEqual(painted, Set(EmakiSceneKind.allCases))
    }

    func testCaseChanges_reachTheWalk() throws {
        XCTAssertEqual(try EmakiFixtures.composition("river-red-gold").month.walks[0].mark, .transformative)
        XCTAssertEqual(try EmakiFixtures.composition("visitor-owl").month.visitor, .owl)
    }
}
```

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiMonthTests.swift
```

- [ ] **Step 2: Run it and see it fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiMonthTests
```

Expected: FAIL to build, "cannot find type 'EmakiComposition' in scope".

- [ ] **Step 3: Write `EmakiMonth.swift`**

```swift
import Foundation

enum EmakiSceneKind: String, Codable, CaseIterable {
    case range, lakes, river, lanterns, tree, still, reeds, rain, snow, meadow, gates, flock
}

enum EmakiVisitor: String, Codable, CaseIterable {
    case owl, hare, crane, goose, goat, crow, frog, fox, kite, dragonfly, deer, turtle
}

enum EmakiRule: String, Codable { case eclipse, blueMoon, noWalks }
enum EmakiMark: String, Codable { case transformative, peaceful, extraordinary }
enum EmakiElement: String, Codable { case fire, earth, air, water }
enum EmakiWeather: String, Codable { case clear, overcast, rain, snow, wind }

enum EmakiSign: String, Codable, CaseIterable {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces
}

enum EmakiTree: String, Codable { case bare, broad, pine, willow, ginkgo }

/// Everything one painting is made from. Plain values: no database objects,
/// no dates, no coordinates that could be placed on a map.
struct EmakiMonth: Codable, Equatable {
    struct Walk: Codable, Equatable {
        var index: Int
        var km, climb, sitMinutes, talkMinutes: Double
        /// Two colors for each photo, as 0...255 RGB.
        var photos: [[[Double]]]
        var condition: EmakiWeather
        var windSpeed, sunElevation: Double
        /// 161 values around 1: how long the walker lingered at each step along the route.
        var dwell: [Double]
        /// Shape only, already turned to its long axis.
        var route: [[Double]]
        /// 65 heights from 0 to 1, or nil without altitude.
        var profile: [Double]?
        var mark: EmakiMark?
        var seekArrivals: Int
        var honorArrival: Bool
        var waypoints: Int
    }

    struct Released: Codable, Equatable {
        var km, sunElevation: Double
    }

    /// Lunation index. Seeds every stream of chance in the painting.
    var id: Int
    var dayOfYear, sunElevation, temperature, humidity: Double
    /// Visits so far to the place walked most, and the walk whose water it is.
    var visits: Int
    var returningWalk: Int?
    var rule: EmakiRule?
    var visitor: EmakiVisitor?
    var meteors, supermoon, winterSolstice: Bool
    var turningPigment: [Double]?
    var element: EmakiElement?
    var sign: EmakiSign?
    /// Overrides the tree the season would choose. Only fixtures set it.
    var tree: EmakiTree?
    var walks: [Walk]
    var released: [Released]
}

struct EmakiComposition: Codable, Equatable {
    var scene: EmakiSceneKind
    var month: EmakiMonth
}
```

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiMonth.swift
```

- [ ] **Step 4: Run the test again.** Same command. Expected: 3 tests PASS.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): describe one moon of walks as plain values"
```

### Task 3: Paper, sky and moon

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiCanvas.swift`, `Pilgrim/Models/Emaki/EmakiCanvas+Land.swift`, `Pilgrim/Models/Emaki/EmakiSign+Stars.swift`, `Pilgrim/Models/Emaki/EmakiStage.swift`, `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Create: `UnitTests/Emaki/EmakiPictureComparison.swift`
- Test: `UnitTests/Emaki/EmakiPictureTests.swift`

**Interfaces:**
- Consumes: tasks 1 and 2
- Produces: `EmakiCanvas` (`brush`, `paper`, `ink`, `lift`, `rows`, `press(_:_:_:grain:)`, `wipe(_:_:_:)`, `pool(_:_:_:)`, `image()`), `EmakiCanvas.Box`, `paintSky`, `paintRidge(_ ridge: EmakiRidge)`, `paintMist(at:height:amount:seed:)`, `paintDot`, `EmakiStage(month:setting:)`, `EmakiSetting`, `EmakiPainter.paint(_ composition: EmakiComposition) -> CGImage?`, and the test helper `assertPictures(_ names: String...)`

- [ ] **Step 1: Write the comparison helper and the failing test**

`UnitTests/Emaki/EmakiPictureComparison.swift`:

```swift
import CoreGraphics
import Foundation
import ImageIO

/// Compares a painting with its 100 x 150 reference picture. Core Graphics
/// and the browser smooth stroke edges differently, so single pixels may
/// differ while the picture is the same.
struct EmakiPictureComparison {
    let meanDifference: Double
    let worstDifference: Double

    init?(painting: CGImage, reference url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let reference = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let expected = Self.bytes(of: reference), let actual = Self.bytes(of: painting),
              painting.width == reference.width * 10, painting.height == reference.height * 10 else { return nil }
        var total = 0.0, worst = 0.0
        for y in 0..<reference.height {
            for x in 0..<reference.width {
                for channel in 0..<3 {
                    var sum = 0
                    for dy in 0..<10 {
                        for dx in 0..<10 {
                            sum += Int(actual[((y * 10 + dy) * painting.width + x * 10 + dx) * 4 + channel])
                        }
                    }
                    let wanted = Double(expected[(y * reference.width + x) * 4 + channel])
                    let difference = abs(Double(sum) / 100 - wanted) / 255
                    total += difference
                    worst = max(worst, difference)
                }
            }
        }
        meanDifference = total / Double(reference.width * reference.height * 3)
        worstDifference = worst
    }

    private static func bytes(of image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? bytes : nil
    }
}
```

`UnitTests/Emaki/EmakiPictureTests.swift`:

```swift
import UIKit
import XCTest
@testable import Pilgrim

/// The limits come from measurement. Matching pictures average 0.001 to
/// 0.002 apart and two different scenes about 0.16. Do not raise a limit to
/// make a case pass: look at the attached picture first.
final class EmakiPictureTests: XCTestCase {
    private static let meanLimit = 0.006
    private static let worstLimit = 0.12

    func assertPictures(_ names: String..., line: UInt = #line) throws {
        for name in names {
            try autoreleasepool {
                let composition = try EmakiFixtures.composition(name)
                let painting = try XCTUnwrap(EmakiPainter.paint(composition), "\(name): no painting", line: line)
                let url = EmakiFixtures.directory.appendingPathComponent("reference/\(name).png")
                let result = try XCTUnwrap(EmakiPictureComparison(painting: painting, reference: url), name, line: line)
                if result.meanDifference > Self.meanLimit || result.worstDifference > Self.worstLimit {
                    let attachment = XCTAttachment(image: UIImage(cgImage: painting))
                    attachment.name = name
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
                XCTAssertLessThanOrEqual(result.meanDifference, Self.meanLimit, "\(name) mean", line: line)
                XCTAssertLessThanOrEqual(result.worstDifference, Self.worstLimit, "\(name) worst", line: line)
            }
        }
    }

    func testMoonWithoutWalks() throws {
        try assertPictures("no-walks")
    }
}
```

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPictureComparison.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPictureTests.swift
```

- [ ] **Step 2: Run it and see it fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: FAIL to build, "cannot find 'EmakiPainter' in scope".

- [ ] **Step 3: Write `EmakiCanvas.swift`**

```swift
import CoreGraphics
import Foundation

/// One sheet of paper: a float buffer that pigments multiply into, and an
/// alpha-only scratch sheet where Core Graphics draws shapes before they are
/// pressed onto the paper as ink.
final class EmakiCanvas {
    static let width = 1000
    static let height = 1500
    static let w = 1000.0
    static let h = 1500.0

    struct Box {
        var x0, y0, x1, y1: Double
        static let page = Box(x0: 0, y0: 0, x1: EmakiCanvas.w, y1: EmakiCanvas.h)
    }

    let pixels: UnsafeMutablePointer<Float>
    /// What mist and water lift toward. Night scenes change it part way.
    var paper: EmakiPigment
    var damp = 1.0
    let brush: CGContext
    private let mask: UnsafeMutablePointer<UInt8>
    private let noise = EmakiNoise.shared

    init?(paper: EmakiPigment) {
        let count = Self.width * Self.height
        let mask = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        mask.initialize(repeating: 0, count: count)
        guard let brush = CGContext(
            data: mask, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else {
            mask.deallocate()
            return nil
        }
        // The reference counts y downward; Core Graphics counts it upward.
        brush.translateBy(x: 0, y: CGFloat(Self.height))
        brush.scaleBy(x: 1, y: -1)
        self.mask = mask
        self.brush = brush
        self.paper = paper
        pixels = .allocate(capacity: count * 3)
        for index in 0..<count {
            pixels[index * 3] = Float(paper.x)
            pixels[index * 3 + 1] = Float(paper.y)
            pixels[index * 3 + 2] = Float(paper.z)
        }
    }

    deinit {
        pixels.deallocate()
        mask.deallocate()
    }

    // MARK: - Single pixels

    @inline(__always)
    func ink(_ index: Int, _ density: Double, _ pigment: EmakiPigment) {
        let k = index * 3
        pixels[k] = Float(Double(pixels[k]) * exp(-density * pigment.x))
        pixels[k + 1] = Float(Double(pixels[k + 1]) * exp(-density * pigment.y))
        pixels[k + 2] = Float(Double(pixels[k + 2]) * exp(-density * pigment.z))
    }

    @inline(__always)
    func lift(_ index: Int, _ amount: Double, _ color: EmakiPigment) {
        let k = index * 3
        pixels[k] += Float((color.x - Double(pixels[k])) * amount)
        pixels[k + 1] += Float((color.y - Double(pixels[k + 1])) * amount)
        pixels[k + 2] += Float((color.z - Double(pixels[k + 2])) * amount)
    }

    /// Runs `row` for every y in the range, several rows at once. A row may
    /// touch only its own pixels and must not draw from an EmakiRandom.
    func rows(_ range: Range<Int>, _ row: @escaping (Int) -> Void) {
        guard !range.isEmpty else { return }
        let bands = min(12, range.count)
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            let from = range.lowerBound + range.count * band / bands
            let to = range.lowerBound + range.count * (band + 1) / bands
            for y in from..<to { row(y) }
        }
    }

    // MARK: - Scratch sheet

    /// Reads the scratch sheet inside `box`, hands each touched pixel to
    /// `apply`, then wipes the scratch sheet clean.
    private func consume(_ box: Box, _ apply: @escaping (_ index: Int, _ x: Int, _ y: Int, _ alpha: Double) -> Void) {
        let x0 = max(0, Int(box.x0)), y0 = max(0, Int(box.y0))
        let x1 = min(Self.width, Int(box.x1)), y1 = min(Self.height, Int(box.y1))
        guard x1 > x0, y1 > y0 else { return }
        brush.flush()
        let mask = self.mask
        rows(y0..<y1) { y in
            for x in x0..<x1 {
                let value = mask[y * Self.width + x]
                if value != 0 { apply(y * Self.width + x, x, y, Double(value) / 255) }
            }
        }
        mask.update(repeating: 0, count: Self.width * Self.height)
    }

    /// Stamps the scratch sheet as pigment. `grain` is how much the paper breaks it up.
    func press(_ pigment: EmakiPigment, _ strength: Double, _ box: Box = .page, grain: Double = 0.5) {
        let noise = self.noise
        consume(box) { index, x, y, alpha in
            let speckle = 1 - grain + 2 * grain * noise(Double(x) * 0.4, Double(y) * 0.4)
            self.ink(index, alpha * strength * speckle, pigment)
        }
    }

    /// Lifts the paper toward a color wherever the scratch sheet was drawn on.
    func wipe(_ color: EmakiPigment, _ amount: Double, _ box: Box = .page) {
        consume(box) { index, _, _, alpha in self.lift(index, alpha * amount, color) }
    }

    /// Like `press`, with the ink pooling, so a flat silhouette reads as one loaded brush.
    func pool(_ pigment: EmakiPigment, _ strength: Double, _ box: Box) {
        let x0 = Double(max(0, Int(box.x0))), y0 = Double(max(0, Int(box.y0)))
        let scale = 110 / (box.y1 - box.y0), noise = self.noise
        consume(box) { index, x, y, alpha in
            let lx = Double(x) - x0, ly = Double(y) - y0
            let pooled = 0.55 + 0.95 * noise.fractal(lx * 0.07 * scale * 1.4 + 3, ly * 0.10 * scale * 1.4, 3)
            let speckle = 0.86 + 0.28 * noise(Double(x) * 0.4, Double(y) * 0.4)
            self.ink(index, alpha * strength * pooled * speckle, pigment)
        }
    }

    // MARK: - Finished picture

    func image() -> CGImage? {
        let bytesPerRow = Self.width * 4
        var bytes = [UInt8](repeating: 255, count: bytesPerRow * Self.height)
        let paperGrain = EmakiPaper.shared.grain, pixels = self.pixels
        bytes.withUnsafeMutableBufferPointer { out in
            let base = out.baseAddress!
            rows(0..<Self.height) { y in
                for x in 0..<Self.width {
                    let index = y * Self.width + x
                    let dx = (Double(x) - Self.w / 2) / Self.w, dy = (Double(y) - Self.h / 2) / Self.h
                    let vignette = 1 - 0.055 * pow((dx * dx + dy * dy).squareRoot() * 1.45, 3)
                    for channel in 0..<3 {
                        let value = Double(pixels[index * 3 + channel])
                        let lit = value * vignette + Double(paperGrain[index]) * (0.45 + 0.75 * value)
                        base[index * 4 + channel] = UInt8((255 * EmakiMath.clamp(lit)).rounded(.toNearestOrEven))
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: Self.width, height: Self.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

/// The sheet's own tooth and fibers, the same under every painting.
struct EmakiPaper {
    static let shared = EmakiPaper()
    let grain: UnsafeMutablePointer<Float>

    private init() {
        let width = EmakiCanvas.width, height = EmakiCanvas.height, noise = EmakiNoise.shared
        let grain = UnsafeMutablePointer<Float>.allocate(capacity: width * height)
        for row in 0..<height {
            for column in 0..<width {
                let x = Double(column), y = Double(row)
                let tooth = (noise(x * 0.9, y * 0.9) - 0.5) * 0.03
                let cloud = (noise.fractal(x * 0.012, y * 0.012, 3) - 0.5) * 0.05
                let laid = (noise(x * 0.02, y * 0.55) - 0.5) * 0.014
                grain[row * width + column] = Float(tooth + cloud + laid)
            }
        }
        let r = EmakiRandom(99)
        for _ in 0..<520 {
            var x = r() * EmakiCanvas.w, y = r() * EmakiCanvas.h, angle = r() * 6.28
            let sign: Double = r() < 0.5 ? -1 : 1
            let shade = sign * (0.012 + r() * 0.022), length = 20 + r() * 90
            var step = 0.0
            while step < length {
                angle += (r() - 0.5) * 0.16
                x += cos(angle)
                y += sin(angle)
                if x > 0, x < EmakiCanvas.w, y > 0, y < EmakiCanvas.h {
                    let index = Int(y) * width + Int(x)
                    grain[index] = Float(Double(grain[index]) + shade)
                }
                step += 1
            }
        }
        self.grain = grain
    }
}
```

- [ ] **Step 4: Write `EmakiCanvas+Land.swift`**

```swift
import CoreGraphics
import Foundation

struct EmakiSky {
    var high, low: EmakiPigment
    var density, reach, glow, glowHeight: Double
}

struct EmakiMoonDisc {
    var x, y, radius: Double
    var tint: EmakiPigment?
}

struct EmakiRidge {
    var x, width, height, base, seed, tone: Double
    var pigment, foot: EmakiPigment
    var snow = 0.0, rough = 1.0, sharp = 1.0, mist = 1.0
    /// Height along the ridge, 0 at its left end and 1 at its right.
    var profile: ((Double) -> Double)?
}

extension EmakiCanvas {

    func paintSky(_ sky: EmakiSky, moon: EmakiMoonDisc) {
        let noise = EmakiNoise.shared
        let mx = moon.x * Self.w, my = moon.y * Self.h, radius = moon.radius * Self.w
        rows(0..<Self.height) { row in
            let y = Double(row)
            for column in 0..<Self.width {
                let x = Double(column), index = row * Self.width + column
                let drift = noise.fractal(x * 0.0028, y * 0.0075) - 0.5
                let at = y / Self.h + drift * 0.13
                let streak = 0.86 + 0.28 * noise(x * 0.006, y * 0.05)
                var wash = sky.density * pow(1 - EmakiMath.smoothstep(0, sky.reach, at), 1.35) * streak
                var glow = sky.glow * exp(-pow((at - sky.glowHeight) / 0.075, 2))
                let distance = ((x - mx) * (x - mx) + (y - my) * (y - my)).squareRoot()
                let edge = radius + (noise(x * 0.05, y * 0.05) - 0.5) * 1.6
                let inside = 1 - EmakiMath.smoothstep(edge - 1.4, edge + 1.4, distance)
                let halo = exp(-max(0, distance - radius) / (radius * 1.1)) * 0.5
                wash *= 1 - halo
                glow *= 1 - halo * 0.4
                if inside > 0 {
                    let sea = EmakiMath.smoothstep(0.46, 0.72, noise.fractal(x * 0.017 + 3, y * 0.017 + 9)) * 0.085
                    wash = EmakiMath.mix(wash, 0.015 + sea, inside)
                    glow *= 1 - inside
                    if let tint = moon.tint {
                        self.ink(index, inside * 0.24 * (0.85 + 0.3 * noise(x * 0.03, y * 0.03)), tint)
                    }
                }
                self.ink(index, wash, sky.high)
                if glow > 0.002 { self.ink(index, glow, sky.low) }
            }
        }
    }

    /// How high the ridge stands above its base in every column.
    private func ridgeLine(_ ridge: EmakiRidge, from x0: Int, to x1: Int) -> [Double] {
        let noise = EmakiNoise.shared, seed = ridge.seed
        let half = ridge.sharp * 0.5
        let steep = EmakiMath.mix(1.05, 1.9, half), plain = EmakiMath.mix(0.8, 0.42, half)
        let jagged = EmakiMath.mix(0.24, 0.66, half), stretch = (ridge.width / 300).squareRoot()
        var top = [Double](repeating: 0, count: x1 - x0 + 1)
        for column in x0...x1 {
            let x = Double(column), u = (x - ridge.x) / ridge.width
            // Beyond the half width the reference gets NaN here and draws nothing.
            let envelope = pow(max(0, 1 - pow(abs(u), 1.25)), steep)
            let shape = ridge.profile?(EmakiMath.clamp((u + 1) / 2)) ?? 1
            let fold = 1 - abs(2 * noise.fractal(x * 0.0105 / stretch + seed, seed * 1.7, 5) - 1)
            let fine = (noise.fractal(x * 0.055 + seed * 3, seed) - 0.5) * 0.11 * ridge.rough
            let rise = envelope * (plain + jagged * fold) * shape + fine * envelope
            top[column - x0] = Double(Float(ridge.height * EmakiMath.clamp(rise, 0, 1.4)))
        }
        return top
    }

    /// Dark crest, washed body with fold marks, foot lost in mist.
    func paintRidge(_ ridge: EmakiRidge) {
        let noise = EmakiNoise.shared, seed = ridge.seed, h = ridge.height, paper = self.paper
        let mist = ridge.mist * damp
        let x0 = max(0, Int(ridge.x - ridge.width)), x1 = min(Self.width - 1, Int(ridge.x + ridge.width))
        guard x1 >= x0 else { return }
        let peaks = ridgeLine(ridge, from: x0, to: x1)
        let foot = ridge.base + h * 0.1, tail = 26 + h * 0.42
        let highest = ridge.base - (peaks.max() ?? 0)
        let firstRow = max(0, Int((highest - 1).rounded(.down))), lastRow = min(Self.height - 1, Int(foot + tail))
        guard lastRow >= firstRow else { return }
        rows(firstRow..<(lastRow + 1)) { row in
            let y = Double(row)
            for column in x0...x1 {
                let place = column - x0, crestY = ridge.base - peaks[place]
                if y < (crestY - 1).rounded(.down) { continue }
                let x = Double(column), v = y - crestY, index = row * Self.width + column
                let side = 1 - EmakiMath.smoothstep(0.7, 1, abs((x - ridge.x) / ridge.width))
                let cover = EmakiMath.smoothstep(-1, 1.2, v) * side
                if cover <= 0 { continue }
                let hasSlope = column > x0 + 6 && column < x1 - 6
                let slope = hasSlope ? (peaks[place + 6] - peaks[place - 6]) / 12 : 0
                let f = EmakiMath.clamp(v / max(30, h * 1.02)), whole = foot - crestY, q = v / whole
                let drift = noise.fractal(x * 0.0045 + seed, y * 0.013, 3)
                let fade = 1 - EmakiMath.smoothstep(0.2 + 0.42 * drift, 0.6 + 0.52 * drift, f * mist)
                let gone = 1 - EmakiMath.smoothstep(0.92, 1 + tail / whole, q + (drift - 0.5) * 0.5)
                self.lift(index, cover * gone, paper)
                if q >= 1 { continue }
                let sx = x + v * slope * 0.55 + (noise.fractal(x * 0.02, y * 0.012, 2) - 0.5) * 34
                let crease = 1 - abs(2 * noise.fractal(sx * 0.021 + seed * 5, v * 0.0055 + seed) - 1)
                let stroke = EmakiMath.smoothstep(0.7, 0.97, crease) * (0.35 + 0.65 * noise(sx * 0.16, v * 0.035))
                let dry = 0.72 + 0.56 * noise(x * 0.33, y * 0.11 + seed)
                let lit = EmakiMath.clamp(0.62 + slope * 0.55, 0.22, 1.15)
                var crest = exp(-v / (2.2 + h * 0.01)) * (0.45 + 0.8 * noise(x * 0.035 + seed, 3))
                var body = (0.2 + 0.3 * lit) * exp(-v / (h * 0.55)) + stroke * 0.62 * lit
                if ridge.snow > 0 {
                    let line = ridge.snow * h * (0.26 + 0.42 * noise.fractal(x * 0.018 + seed, v * 0.012, 3))
                    let bare = EmakiMath.smoothstep(line * 0.72, line * 1.12, v)
                    body = body * bare + stroke * 0.16 * (1 - bare) * lit
                    crest *= 0.34
                }
                let sunk = 1 - EmakiMath.smoothstep(0.45, 0.97, q + (drift - 0.5) * 0.35)
                let density = ridge.tone * (crest * 1.25 + body) * dry * fade * cover * sunk
                let turn = EmakiMath.smoothstep(0.12, 0.75, f)
                self.ink(index, density * (1 - turn * 0.72), ridge.pigment)
                self.ink(index, density * turn * 1.05, ridge.foot)
            }
        }
    }

    func paintMist(at y: Double, height: Double, amount: Double, seed: Double = 0) {
        let noise = EmakiNoise.shared, paper = self.paper
        let from = max(0, Int(y - height * 2.4)), to = min(Self.height, Int((y + height * 2.4).rounded(.up)))
        guard to > from else { return }
        rows(from..<to) { row in
            for column in 0..<Self.width {
                let drift = noise.fractal(Double(column) * 0.004 + seed, Double(row) * 0.011, 3) - 0.5
                let q = (Double(row) - y) / height + drift * 1.7
                self.lift(row * Self.width + column, amount * exp(-q * q * 1.5), paper)
            }
        }
    }

    func paintDot(x: Double, y: Double, radius: Double, amount: Double, color: EmakiPigment) {
        var row = max(0, Int(y - radius - 1))
        while Double(row) < min(Self.h, y + radius + 2) {
            var column = max(0, Int(x - radius - 1))
            while Double(column) < min(Self.w, x + radius + 2) {
                let dx = Double(column) - x, dy = Double(row) - y
                let edge = EmakiMath.smoothstep(radius - 0.8, radius + 0.8, (dx * dx + dy * dy).squareRoot())
                lift(row * Self.width + column, amount * (1 - edge), color)
                column += 1
            }
            row += 1
        }
    }
}
```

- [ ] **Step 5: Write `EmakiSign+Stars.swift`**

```swift
import CoreGraphics

extension EmakiSign {
    /// Points in a unit box, y downward.
    var stars: [CGPoint] {
        let points: [(Double, Double)] = switch self {
        case .aries: [(0.08, 0.62), (0.42, 0.38), (0.74, 0.3), (0.9, 0.42)]
        case .taurus: [(0.05, 0.1), (0.34, 0.4), (0.48, 0.52), (0.42, 0.62), (0.58, 0.6), (0.7, 0.78), (0.16, 0.3), (0.95, 0.92)]
        case .gemini: [(0.22, 0.08), (0.44, 0.06), (0.26, 0.34), (0.48, 0.32), (0.2, 0.62), (0.52, 0.6), (0.14, 0.9), (0.6, 0.88)]
        case .cancer: [(0.5, 0.1), (0.5, 0.42), (0.46, 0.56), (0.18, 0.86), (0.82, 0.8)]
        case .leo: [(0.2, 0.14), (0.1, 0.28), (0.18, 0.42), (0.3, 0.44), (0.34, 0.62), (0.76, 0.46), (0.96, 0.6), (0.78, 0.66)]
        case .virgo: [(0.06, 0.34), (0.26, 0.4), (0.44, 0.36), (0.6, 0.22), (0.48, 0.58), (0.4, 0.88), (0.72, 0.6), (0.92, 0.72)]
        case .libra: [(0.5, 0.1), (0.22, 0.36), (0.76, 0.34), (0.18, 0.7), (0.7, 0.74)]
        case .scorpio: [(0.9, 0.1), (0.94, 0.24), (0.9, 0.38), (0.7, 0.34), (0.6, 0.44), (0.54, 0.66), (0.44, 0.84), (0.26, 0.9),
            (0.12, 0.8), (0.18, 0.68)]
        case .sagittarius: [(0.3, 0.3), (0.48, 0.22), (0.62, 0.36), (0.44, 0.46), (0.66, 0.56), (0.46, 0.66), (0.8, 0.44), (0.24, 0.56)]
        case .capricorn: [(0.06, 0.2), (0.16, 0.28), (0.46, 0.36), (0.92, 0.32), (0.74, 0.62), (0.52, 0.8), (0.3, 0.6)]
        case .aquarius: [(0.06, 0.3), (0.26, 0.22), (0.42, 0.28), (0.5, 0.18), (0.58, 0.34), (0.72, 0.56), (0.64, 0.74), (0.84, 0.86)]
        case .pisces: [(0.1, 0.14), (0.16, 0.34), (0.3, 0.6), (0.42, 0.86), (0.6, 0.74), (0.78, 0.66), (0.92, 0.6), (0.9, 0.74),
            (0.8, 0.78)]
        }
        return points.map { CGPoint(x: $0.0, y: $0.1) }
    }
}
```

- [ ] **Step 6: Write `EmakiStage.swift`**

```swift
import Foundation

/// How a scene wants its page prepared, in fractions of the page.
struct EmakiSetting {
    var horizon: Double
    var isLeft: Bool?
    var skyDensity = 1.0, glow = 1.0, stars = 1.0, gray = 0.0
    var skyReach: Double?
    var glowHeight: Double?
    var moonX: Double?
    var moonY = 0.15, moonRadius = 0.085
    var paleMoon = false
    /// Replaces the season's land, foot and water where a scene has its own.
    var land, foot, water: EmakiPigment?
}

/// One painting under way: the sheet, its pigments, its stream of chance and
/// where the walker stands. Scenes paint onto it from back to front.
final class EmakiStage {
    static let starlight = EmakiPigment(0.99, 0.97, 0.9)

    let month: EmakiMonth
    let canvas: EmakiCanvas
    let ground: EmakiGround
    let moon: EmakiMoonDisc
    let horizon: Double
    let isLeft: Bool
    /// Trees lean this much when any walk of the month was windy.
    let lean: Double
    let r: EmakiRandom
    /// Set by whoever paints the pilgrim; rule-breaking finishes keep the red hat.
    var pilgrim: (x: Double, y: Double, reach: Double)?
    /// Where still water shows the moon again.
    var reflectionY: Double?

    init?(month: EmakiMonth, setting original: EmakiSetting) {
        var setting = original
        if month.rule == .eclipse {
            setting.skyDensity = 0.1
            setting.glow = 0.1
            setting.stars = 0
        }
        let r = EmakiRandom(month.id * 7919)
        let light = EmakiLight.at(sun: month.sunElevation)
        var ground = EmakiGround.on(day: month.dayOfYear)
        let day = EmakiMath.smoothstep(-12, -2, month.sunElevation)
        let isLeft = setting.isLeft ?? (r() < 0.5)
        var low = light.low.blended(ground.air, 0.5 * day + 0.1)
        if let turning = month.turningPigment { low = low.blended(EmakiPigment(turning), 0.65) }
        low = EmakiInk.clean(low)
        let high = light.high.blended(ground.high, 0.45 * day).blended(.slate, setting.gray)
        ground.land = setting.land ?? ground.land
        ground.foot = setting.foot ?? ground.foot
        ground.water = setting.water ?? ground.water
        let warmth = EmakiMath.clamp((month.temperature - 5) / 25)
        let paper = EmakiPigment(0.945, 0.942, 0.92).blended(EmakiPigment(0.965, 0.936, 0.882), warmth)
        let sky = EmakiSky(
            high: high, low: low, density: light.density * setting.skyDensity * (month.winterSolstice ? 1.18 : 1),
            reach: setting.skyReach ?? light.reach * setting.horizon / 0.475,
            glow: light.glow * setting.glow, glowHeight: setting.glowHeight ?? setting.horizon * 0.5)
        let moonX = setting.moonX ?? (isLeft ? EmakiMath.mix(0.22, 0.34, r()) : EmakiMath.mix(0.66, 0.78, r()))
        let isTinted = month.sunElevation > -8 && !setting.paleMoon
        let moon = EmakiMoonDisc(
            x: moonX, y: setting.moonY, radius: setting.moonRadius * (month.supermoon ? 1.2 : 1),
            tint: isTinted ? low.blended(.ochre, 0.35) : nil)
        if let element = month.element {
            let tint: EmakiPigment = switch element {
            case .fire: .rust
            case .earth: .ochre
            case .air: .mizu
            case .water: .indigo
            }
            ground.land = ground.land.blended(tint, 0.16)
            ground.foot = ground.foot.blended(tint, 0.16)
            ground.leaf = ground.leaf.blended(tint, 0.16)
        }
        guard let canvas = EmakiCanvas(paper: paper) else { return nil }
        canvas.damp = EmakiMath.mix(0.92, 1.12, EmakiMath.clamp((month.humidity - 40) / 50))
        self.month = month
        self.canvas = canvas
        self.ground = ground
        self.moon = moon
        self.r = r
        self.isLeft = isLeft
        horizon = setting.horizon
        let isWindy = month.walks.contains { $0.condition == .wind }
        lean = isWindy ? (isLeft ? 0.35 : -0.35) : 0
        canvas.paintSky(sky, moon: moon)
        if light.stars > 0 { paintStars(light.stars * setting.stars) }
        paintSign()
    }

    private func isNearMoon(_ x: Double, _ y: Double, _ radii: Double) -> Bool {
        let dx = x - moon.x * EmakiCanvas.w, dy = y - moon.y * EmakiCanvas.h
        return (dx * dx + dy * dy).squareRoot() < moon.radius * EmakiCanvas.w * radii
    }

    private func paintStars(_ amount: Double) {
        var count = 0.0
        while count < 230 * amount {
            count += 1
            let x = r() * EmakiCanvas.w, y = pow(r(), 1.5) * EmakiCanvas.h * 0.36, radius = 0.5 + r() * r() * r() * 2.6
            if isNearMoon(x, y, 1.5) { continue }
            canvas.paintDot(x: x, y: y, radius: radius, amount: 0.35 + r() * 0.6, color: Self.starlight)
        }
        guard month.meteors else { return }
        for _ in 0..<5 {
            let x = r() * EmakiCanvas.w, y = r() * EmakiCanvas.h * 0.22, length = 60 + r() * 130
            if isNearMoon(x, y, 2) { continue }
            var k = 0.0
            while k < length {
                let left = 1 - k / length
                canvas.paintDot(
                    x: x - k * 0.86, y: y + k * 0.5, radius: 0.3 + 1.1 * left * 0.8,
                    amount: 0.55 * pow(left, 1.5), color: Self.starlight)
                k += 0.5
            }
        }
    }

    /// The full moon's zodiac sign, as unlabeled stars in a night sky.
    private func paintSign() {
        guard let sign = month.sign, month.sunElevation <= -6 else { return }
        let side: Double = isLeft ? 1 : -1, x0 = 0.5 + side * 0.19, y0 = min(0.09, horizon * 0.2), size = 0.22
        for (index, star) in sign.stars.enumerated() {
            let x = (x0 + (star.x - 0.5) * size * 1.5) * EmakiCanvas.w, y = (y0 + star.y * size * 0.62) * EmakiCanvas.h
            canvas.paintDot(x: x, y: y, radius: 6, amount: 0.16, color: EmakiPigment(0.8, 0.88, 0.99))
            canvas.paintDot(x: x, y: y, radius: 2.1 + Double(index % 3) * 0.5, amount: 0.95, color: EmakiPigment(0.99, 0.98, 0.93))
        }
    }
}
```

- [ ] **Step 7: Write `EmakiPainter.swift`**

```swift
import CoreGraphics

/// Turns one moon's values into a picture. Slow enough that callers must
/// stay off the main thread.
enum EmakiPainter {
    static func paint(_ composition: EmakiComposition) -> CGImage? {
        let month = composition.month
        if month.rule == .noWalks { return emptyMoon(month)?.canvas.image() }
        let stage: EmakiStage?
        switch composition.scene {
        default: stage = nil
        }
        return stage?.canvas.image()
    }

    /// No walks at all: bare paper, sky and moon.
    private static func emptyMoon(_ month: EmakiMonth) -> EmakiStage? {
        EmakiStage(month: month, setting: EmakiSetting(
            horizon: 0.62, skyReach: 0.56, glowHeight: 0.5, moonX: month.id % 2 == 0 ? 0.36 : 0.64, moonY: 0.3, moonRadius: 0.135))
    }
}
```

The `default` goes away in task 10, when all twelve scenes have a case.

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiCanvas.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiCanvas+Land.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiSign+Stars.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiStage.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPainter.swift
```

- [ ] **Step 8: Run the test again.** Same command. Expected: PASS, with a mean near 0.001.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint paper, sky, stars and moon"
```

### Task 4: Mountains, and the first speed check

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiScene+Range.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`, `UnitTests/Emaki/EmakiPictureTests.swift`
- Test: `UnitTests/Emaki/EmakiSpeedTests.swift`

**Interfaces:**
- Consumes: `EmakiStage`, `paintRidge`, `paintMist`
- Produces: `extension EmakiPainter { static func range(_ month: EmakiMonth) -> EmakiStage? }`. Every scene has this shape.

**Translate:** `scenes.js` lines 552–597 (`range`, down to the end of the tier loop). Stop there: with no walks, nothing after the loop paints. The rest comes in task 5.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testMountainsOfReleasedWalks() throws {
        try assertPictures("released-only")
    }
```

`UnitTests/Emaki/EmakiSpeedTests.swift`:

```swift
import XCTest
@testable import Pilgrim

/// Prints the time for every case that paints. The number that matters is
/// from a Release build on a real phone; see task 13.
final class EmakiSpeedTests: XCTestCase {
    func testPaintingTimes() throws {
        var slowest = (name: "", seconds: 0.0), painted = 0
        for name in try EmakiFixtures.names() {
            try autoreleasepool {
                let composition = try EmakiFixtures.composition(name)
                let start = ContinuousClock.now
                guard EmakiPainter.paint(composition) != nil else { return }
                let elapsed = (ContinuousClock.now - start) / .seconds(1)
                painted += 1
                if elapsed > slowest.seconds { slowest = (name, elapsed) }
                print("EMAKI \(name) \(String(format: "%.2f", elapsed))s")
            }
        }
        print("EMAKI painted \(painted), slowest \(slowest.name) \(String(format: "%.2f", slowest.seconds))s")
        XCTAssertGreaterThan(painted, 0)
        #if !DEBUG && !targetEnvironment(simulator)
        XCTAssertLessThan(slowest.seconds, 2)
        #endif
    }
}
```

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiSpeedTests.swift
```

- [ ] **Step 2: Run the picture tests and see the new one fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: `testMountainsOfReleasedWalks` FAILS with "released-only: no painting".

- [ ] **Step 3: Write `EmakiScene+Range.swift`** with the setting `EmakiSetting(horizon: 0.36, skyReach: 0.34, glowHeight: 0.22, moonY: 0.125, moonRadius: 0.062)`, then add `case .range: stage = range(month)` to the painter.

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiScene+Range.swift
```

- [ ] **Step 4: Run the picture and speed tests.** Expected: PASS. This case matched the reference exactly in the trial, so expect a mean near 0.001.

- [ ] **Step 5: Time it on a phone, if one is connected.** Ask the owner to connect an iPhone. If it takes over 0.7 s here, stop and report before painting more scenes: the busiest scenes will cost several times as much.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): raise mountains from released walks"
```

### Task 5: High range and the shared strokes

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiStage+Strokes.swift`
- Create: `Pilgrim/Models/Emaki/EmakiStage+River.swift`
- Create: `Pilgrim/Models/Emaki/EmakiStage+Trees.swift`
- Create: `Pilgrim/Models/Emaki/EmakiStage+Marks.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Interfaces:**
- Consumes: tasks 1 to 4
- Produces: every stroke in the table below. Later tasks use them by these names.

```swift
struct EmakiRiverPoint { var x, y, halfWidth: Double }

struct EmakiRiverShape {
    var startX = 0.5, endX = 0.5, sway = 0.3, power = 1.9, farWidth = 3.0, nearWidth = 110.0
}

extension EmakiStage {
    /// JavaScript's ellipse: centre, radii, and a turn in radians.
    func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, turn: Double = 0) {
        let brush = canvas.brush
        var transform = CGAffineTransform(translationX: x, y: y).rotated(by: turn)
        brush.addPath(CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &transform))
        brush.fillPath()
    }
}
```

`EmakiStage+Trees.swift` starts with the pine, already checked (put it in `extension EmakiCanvas`):

```swift
import CoreGraphics
import Foundation

extension EmakiCanvas {
    func line(_ a: CGPoint, _ b: CGPoint, width: Double, alpha: Double) {
        brush.setAlpha(alpha)
        brush.setLineWidth(width)
        brush.move(to: a)
        brush.addLine(to: b)
        brush.strokePath()
    }

    /// Draws on the scratch sheet; the caller presses it.
    func sketchPine(x: Double, y: Double, height h: Double, _ r: EmakiRandom, lean: Double) {
        brush.setLineCap(.round)
        var spine: [CGPoint] = [], px = x
        for step in 0...10 {
            let q = Double(step) / 10
            px += (sin(q * 4 + lean * 20) * 0.035 + lean * 0.1) * h * 0.5
            spine.append(CGPoint(x: px, y: y - q * h))
        }
        for step in 0..<10 {
            let alpha = 0.55 + r() * 0.3
            line(spine[step], spine[step + 1], width: max(0.6, h * 0.021 * (1 - Double(step) / 13)), alpha: alpha)
        }
        let clusters = 9 + Int(h / 16)
        for cluster in 0..<clusters {
            let q = 0.34 + 0.66 * pow(Double(cluster) / Double(clusters - 1), 0.85)
            let stem = spine[min(10, Int(q * 10))], spread = h * 0.24 * (1.12 - q * 0.82)
            let side: Double = cluster % 2 == 0 ? -1 : 1
            let bx = stem.x + side * spread * (0.25 + r() * 0.75)
            let by = y - q * h + spread * 0.12 * (r() - 0.3)
            brush.setAlpha(0.4)
            brush.setLineWidth(max(0.4, h * 0.006))
            brush.move(to: CGPoint(x: stem.x, y: y - q * h + h * 0.02))
            brush.addQuadCurve(to: CGPoint(x: bx, y: by), control: CGPoint(x: (stem.x + bx) / 2, y: by + h * 0.02))
            brush.strokePath()
            let needles = Int(26 + h * 0.24), dark = 0.22 + r() * 0.5
            for _ in 0..<needles {
                let ox = (r() + r() - 1) * spread * 0.78
                let oy = (r() + r() - 1) * h * 0.035 - abs(ox) * 0.05
                let angle = -1.57 + ox / spread + (r() - 0.5) * 0.7
                let length = h * (0.028 + r() * 0.045)
                let alpha = dark * (0.35 + r() * 0.65)
                let width = max(0.35, h * 0.0042 * (0.6 + r()))
                let from = CGPoint(x: bx + ox, y: by + oy)
                line(from, CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length), width: width, alpha: alpha)
            }
        }
    }
}
```

Pin the first Review Focus line here. Create `UnitTests/Emaki/EmakiEdgeTests.swift`, register it, and see it fail before adding the guard to `riverPoints` (use 1 when the length of a route is 0):

```swift
import XCTest
@testable import Pilgrim

final class EmakiEdgeTests: XCTestCase {
    func testRouteWithoutLength_stillPaints() throws {
        for route in [[[0.0, 0.0], [0.0, 0.0]], [[0.0, 0.0], [1.0, 0.0]], [[0.0, 0.0], [0.0, 1.0]]] {
            for name in ["range"] {
                var composition = try EmakiFixtures.composition(name)
                for index in composition.month.walks.indices { composition.month.walks[index].route = route }
                XCTAssertNotNil(EmakiPainter.paint(composition), "\(name) \(route)")
            }
        }
    }
}
```

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 68–84 `brush`, `curve` | `func taper(_ points: [CGPoint], from: Double, to: Double, belly: Double = 0)`, `func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, steps: Int = 12) -> [CGPoint]` |
| `scenes.js` 93–99 `wash` | `func wash(_ pigment: EmakiPigment, _ density: @escaping (Double, Double) -> Double)` |
| `scenes.js` 101–142 `pilgrim` | `func paintPilgrim(x: Double, y: Double, height: Double, facing: Double)`, which also sets `pilgrim` |
| `scenes.js` 145–199 `flow` | `func paintFlow(_ points: [EmakiRiverPoint], tone: Double = 1)` |
| `scenes.js` 200–223 `river` | `func riverPoints(_ walk: EmakiMonth.Walk, far: Double, near: Double, _ shape: EmakiRiverShape) -> [EmakiRiverPoint]` |
| `scenes.js` 347–386 `gateIn` | `func paintGate(x: Double, y: Double, height: Double, tone: Double)` |
| `engine.js` 242–289 `pine` | `func sketchPine(x:y:height:_:lean:)`, printed below |
| `engine.js` 290–413 `trunk`, `blossom`, `veil`, `birds`, `gold` | `sketchTrunk`, `paintBlossom`, `paintVeil`, `paintBirds`, `paintGold` |
| `compose.js` 104–114 `lantern`; 165–249 `haze`, `murmur`, `flowers` | `paintLantern`, `paintHaze`, `paintMurmur`, `paintFlowers` |
| `dress.js` 1–146, everything above `SIGNS` | `EmakiMarks` (what the month earned) and `func place(_ spots: EmakiSpots)`, `func paintFarHills(...)`, `func paintAir(horizon: Double)` |
| `scenes.js` 598–626, rest of `range` | `range` |

`EmakiSpots` has one optional field per mark (`birds`, `gold`, `bloom`, `red`, `grove`, `gate`, `stones`, `flowers`), each a small struct of place and size, so a scene reads as a list of where things may go.

The returning lake arrives in task 7. Until then leave out the branch of `range` that starts with `if (home(m))`. No case before task 7 reaches it.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testHighRange() throws {
        try assertPictures("range", "range-red-gold", "range-bloom-gate", "range-night")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: `testHighRange` FAILS: the path, the walker and the marks are missing.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`.
- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint high range and the shared strokes"
```

### Task 6: Lakes and river

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiStage+Lake.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Lakes.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+River.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Interfaces:**
- Consumes: strokes from task 5
- Produces: `paintLake`, `paintIslet`, `veiled`, `paintMirror`, `paintReleasedRange`, and

```swift
struct EmakiLake {
    let outline: [CGPoint]
    let x, y, width, tilt, scale: Double
    /// True well inside the shore, where a leaf or boat may float.
    let contains: (Double, Double) -> Bool
}
```

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 225–304 `lake` | `@discardableResult func paintLake(_ walk: EmakiMonth.Walk, x: Double, y: Double, width: Double, tilt: Double = 0.36, depth: Double = 0.5, tone: Double = 1) -> EmakiLake` |
| `scenes.js` 306–346 `islet`, `veiled`, `home` | `paintIslet`, `func veiled(_ paper: EmakiPigment, _ paint: () -> Void)`, `var returningWalk: EmakiMonth.Walk?` |
| `compose.js` 79–98 `mirror`; 134–164 `range` | `paintMirror`, `func paintReleasedRange(base: Double)` |
| `scenes.js` 627–691 `lakes`; 692–756 `river` | `lakes`, `river` |

In `lakes`, treat `back` as false until task 7. In `EmakiEdgeTests`, change the list of names to `["range", "lakes", "river"]`. See it crash, then use 1 in `paintLake` when the width or height of a route is 0.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testLakeCountry() throws {
        try assertPictures("lakes", "lakes-red-gold", "lakes-bloom-gate", "lakes-night")
    }

    func testRiverValley() throws {
        try assertPictures("river", "river-red-gold", "river-bloom-gate", "river-night")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new tests FAIL with "no painting", because `EmakiPainter` returns nil for these scenes.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Add each scene to the switch in `EmakiPainter.paint`:

```swift
        case .lakes: stage = lakes(month)
        case .river: stage = river(month)
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint lakes and river"
```

### Task 7: The great tree and the returning lake

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiScene+Tree.swift`
- Create: `Pilgrim/Models/Emaki/EmakiStage+GreatTrees.swift`
- Create: `Pilgrim/Models/Emaki/EmakiStage+ReturningLake.swift`
- Create: `Pilgrim/Models/Emaki/EmakiAnimal.swift`
- Create: `Pilgrim/Models/Emaki/EmakiSVGPath.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Interfaces:**
- Consumes: strokes from task 5, `canvas.pool`
- Produces: `paintReturningLake`, `paintAnimal`, `EmakiSVGPath.path(_ data: String) -> CGPath?`

Animal shapes are SVG path strings. They use `M`, `L`, `C`, `Z`, lowercase `l`, and `A` only for full circles (a start point and an end 0.1 to its right). Start with the parser and its test, `UnitTests/Emaki/EmakiSVGPathTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiSVGPathTests: XCTestCase {
    func testLinesAndCurves() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M10 20L30 20C30 40 10 40 10 20Z"))
        XCTAssertEqual(path.boundingBoxOfPath.minX, 10, accuracy: 0.001)
        XCTAssertEqual(path.boundingBoxOfPath.width, 20, accuracy: 0.001)
        XCTAssertTrue(path.contains(CGPoint(x: 20, y: 25)))
    }

    func testRelativeLine() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M43 60l0 5"))
        XCTAssertEqual(path.currentPoint, CGPoint(x: 43, y: 65))
    }

    func testFullCircle_hangsBelowItsStart() throws {
        let path = try XCTUnwrap(EmakiSVGPath.path("M40 24A11 11 0 1 0 40.1 24Z"))
        XCTAssertTrue(path.contains(CGPoint(x: 40, y: 35)))
        XCTAssertFalse(path.contains(CGPoint(x: 40, y: 20)))
        XCTAssertEqual(path.boundingBoxOfPath.height, 22, accuracy: 0.3)
    }

    func testBrokenData_isNil() {
        XCTAssertNil(EmakiSVGPath.path("M10"))
        XCTAssertNil(EmakiSVGPath.path("L10 10"))
        XCTAssertNil(EmakiSVGPath.path("M1 1X2 2"))
    }
}
```

`Pilgrim/Models/Emaki/EmakiSVGPath.swift`:

```swift
import CoreGraphics
import Foundation

/// Reads the small part of SVG path syntax the animals are drawn in.
enum EmakiSVGPath {
    static func path(_ data: String) -> CGPath? {
        let path = CGMutablePath()
        let scanner = Scanner(string: data)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        func numbers(_ count: Int) -> [Double]? {
            var values: [Double] = []
            for _ in 0..<count {
                guard let value = scanner.scanDouble() else { return nil }
                values.append(value)
            }
            return values
        }
        while !scanner.isAtEnd {
            guard let command = scanner.scanCharacter() else { return nil }
            if path.isEmpty, command != "M" { return nil }
            switch command {
            case "M":
                guard let n = numbers(2) else { return nil }
                path.move(to: CGPoint(x: n[0], y: n[1]))
            case "L":
                guard let n = numbers(2) else { return nil }
                path.addLine(to: CGPoint(x: n[0], y: n[1]))
            case "l":
                guard let n = numbers(2) else { return nil }
                path.addLine(to: CGPoint(x: path.currentPoint.x + n[0], y: path.currentPoint.y + n[1]))
            case "C":
                guard let n = numbers(6) else { return nil }
                path.addCurve(
                    to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]), control2: CGPoint(x: n[2], y: n[3]))
            case "A":
                // Only full circles are drawn this way: they hang below their start point.
                guard let n = numbers(7) else { return nil }
                let start = path.currentPoint
                path.addEllipse(in: CGRect(x: start.x - n[0], y: start.y, width: n[0] * 2, height: n[1] * 2))
                path.move(to: start)
            case "Z":
                path.closeSubpath()
            default:
                return nil
            }
        }
        return path
    }
}
```

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 387–551 `upright`, `greatPine`, `greatWillow` | `sketchGinkgo`, `paintGreatPine`, `paintGreatWillow` |
| `scenes.js` 849–983 `tree` | `tree` |
| `marks.js` 256–439 `STEPS`, `returning`; 449 `m0` | `@discardableResult func paintReturningLake(_ walk: EmakiMonth.Walk, x: Double, y: Double, width: Double, tilt: Double = 0.42) -> EmakiLake` |
| `marks.js` 212–254 `animal`; the `heron` entry of `V` | `func paintAnimal(_ animal: EmakiAnimal, x: Double, y: Double, height: Double, facing: Double)` |

Then fill in the branches left out in tasks 5 and 6: `range` and `lakes` call `paintReturningLake` when `returningWalk` is set and `visits` is 3 or more. The steps are `CairnTier`'s numbers (3, 7, 12, 42, 77, 108), with 1 below them.

`returning` seeds its chance from the 41st point of the route. A short route has none, so use the last point instead, and add to `EmakiEdgeTests`:

```swift
    func testReturningLake_withShortRoute_stillPaints() throws {
        var composition = try EmakiFixtures.composition("lake-108")
        composition.month.walks[0].route = [[0, 0], [1, 0.5], [0.2, 0.8]]
        XCTAssertNotNil(EmakiPainter.paint(composition))
    }
```

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testGreatTree() throws {
        try assertPictures("tree", "tree-red-gold", "tree-bloom-gate", "tree-night")
    }

    func testTreesOfTheYear() throws {
        try assertPictures("tree-pine-200", "tree-pine-10", "tree-willow-150", "tree-ginkgo-300", "tree-bare-20")
    }

    func testReturningLake() throws {
        try assertPictures("lake-3", "lake-7", "lake-12", "lake-42", "lake-77", "lake-108")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new tests FAIL with "no painting", because `EmakiPainter` returns nil for these scenes.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Add each scene to the switch in `EmakiPainter.paint`:

```swift
        case .tree: stage = tree(month)
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint the great tree and the returning lake"
```

### Task 8: Still water, lanterns and the flock

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiScene+Still.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Lanterns.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Flock.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 984–1068 `still` | `still`, which sets `reflectionY` |
| `scenes.js` 757–848 `lanterns` | `lanterns` |
| `scenes.js` 1682–1764 `flock` | `flock` |

Still water reads rows above itself. Copy the upper half of the pixels first, as the reference does with `b.slice`, and free the copy when done.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testStillWater() throws {
        try assertPictures("still", "still-red-gold", "still-bloom-gate", "still-night")
    }

    func testNightOfLanterns() throws {
        try assertPictures("lanterns", "lanterns-red-gold", "lanterns-bloom-gate", "lanterns-night", "meteors")
    }

    func testGreatFlock() throws {
        try assertPictures("flock", "flock-red-gold", "flock-bloom-gate", "flock-night")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new tests FAIL with "no painting", because `EmakiPainter` returns nil for these scenes.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Add each scene to the switch in `EmakiPainter.paint`:

```swift
        case .still: stage = still(month)
        case .lanterns: stage = lanterns(month)
        case .flock: stage = flock(month)
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint still water, lanterns and the flock"
```

### Task 9: Reeds, rain and snow

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiScene+Reeds.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Rain.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Snow.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 1069–1164 `reeds` | `reeds` |
| `scenes.js` 1165–1297 `rain` | `rain` |
| `scenes.js` 1298–1403 `snow` | `snow` |

Each of these is over 100 lines as one function. Split where the reference has a blank line or a comment: far hills, subject, foreground. In `rain`, `paintAir` ignores the month's rainy walks, because rain is already the subject.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testReedsInWind() throws {
        try assertPictures("reeds", "reeds-red-gold", "reeds-bloom-gate", "reeds-night")
    }

    func testBridgeInRain() throws {
        try assertPictures("rain", "rain-red-gold", "rain-bloom-gate", "rain-night")
    }

    func testSnowfield() throws {
        try assertPictures("snow", "snow-red-gold", "snow-bloom-gate", "snow-night")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new tests FAIL with "no painting", because `EmakiPainter` returns nil for these scenes.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Add each scene to the switch in `EmakiPainter.paint`:

```swift
        case .reeds: stage = reeds(month)
        case .rain: stage = rain(month)
        case .snow: stage = snow(month)
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint reeds, rain and snow"
```

### Task 10: The meadow and the avenue of gates

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiScene+Meadow.swift`
- Create: `Pilgrim/Models/Emaki/EmakiScene+Gates.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 1404–1522 `meadow` | `meadow` |
| `scenes.js` 1523–1681 `gates` | `gates` |

`bloom` in the meadow makes its own `EmakiRandom` from `Int(x * 131 + y * 17)`. Keep that, so overlapping passes of one flower line up.

Now every scene has a case, so delete the `default` from the switch. The compiler then guards against a missing scene.

Add the empty palette from the Review Focus to `EmakiEdgeTests`:

```swift
    func testMeadowWithoutPhotos_paintsGrass() throws {
        var composition = try EmakiFixtures.composition("meadow")
        for index in composition.month.walks.indices { composition.month.walks[index].photos = [] }
        XCTAssertNotNil(EmakiPainter.paint(composition))
    }
```

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testFlowerMeadow() throws {
        try assertPictures("meadow", "meadow-red-gold", "meadow-bloom-gate", "meadow-night")
    }

    func testAvenueOfGates() throws {
        try assertPictures("gates", "gates-red-gold", "gates-bloom-gate", "gates-night")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new tests FAIL with "no painting", because `EmakiPainter` returns nil for these scenes.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Add each scene to the switch in `EmakiPainter.paint`:

```swift
        case .meadow: stage = meadow(month)
        case .gates: stage = gates(month)
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint the meadow and the avenue of gates"
```

### Task 11: The twelve visitors

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiStage+Visitor.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `marks.js` 34–197 `V` | the remaining cases of `EmakiAnimal`, with the path strings copied unchanged |
| `marks.js` 440–448 `AIR`, `SIZE`, `visit` | `func paintVisitor(_ visitor: EmakiVisitor, in scene: EmakiSceneKind)` |
| `scenes.js` 1829–1849 `PERCH`, `perch` | `func perch(in scene: EmakiSceneKind) -> CGPoint` |

`perch` in the rain scene also paints the bank the frog sits on, so call it once, and only for visitors on the ground. In `EmakiPainter.paint`, call `paintVisitor` after the scene and before the finish.

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testVisitors() throws {
        try assertPictures("visitor-owl", "visitor-hare", "visitor-crane", "visitor-goose", "visitor-goat", "visitor-crow",
            "visitor-frog", "visitor-fox", "visitor-kite", "visitor-dragonfly", "visitor-deer", "visitor-turtle")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: the new test FAILS on the worst difference, because the animals are missing.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Then call it from `EmakiPainter.paint`:

```swift
        if let visitor = month.visitor { stage?.paintVisitor(visitor, in: composition.scene) }
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint the twelve visitors"
```

### Task 12: The moons that break the rules

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiStage+Finish.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `UnitTests/Emaki/EmakiPictureTests.swift`

**Translate** (from `docs/superpowers/reference/emaki/`):

| Reference | Swift |
|---|---|
| `scenes.js` 1778–1828 `finish`, 1850 `lf2` | `func finish(_ rule: EmakiRule)` |

Add the last edge cases from the Review Focus to `EmakiEdgeTests`:

```swift
    func testOneWalkAndSixtyWalks_paintInEveryScene() throws {
        for scene in EmakiSceneKind.allCases {
            var composition = try EmakiFixtures.composition(scene.rawValue)
            let walks = composition.month.walks
            composition.month.walks = [walks[0]]
            XCTAssertNotNil(EmakiPainter.paint(composition), "\(scene) with one walk")
            composition.month.walks = (0..<60).map { index in
                var walk = walks[index % walks.count]
                walk.index = index
                return walk
            }
            XCTAssertNotNil(EmakiPainter.paint(composition), "\(scene) with sixty walks")
        }
    }

    func testExtremeValues_paint() throws {
        for (sun, day, temperature, humidity) in [(90.0, 1.0, 48.0, 100.0), (-40, 366, -35, 0)] {
            var composition = try EmakiFixtures.composition("lakes")
            composition.month.sunElevation = sun
            composition.month.dayOfYear = day
            composition.month.temperature = temperature
            composition.month.humidity = humidity
            XCTAssertNotNil(EmakiPainter.paint(composition))
        }
    }

    func testTwoPaintingsAtOnce_matchOneAtATime() throws {
        let composition = try EmakiFixtures.composition("river")
        let alone = try XCTUnwrap(EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        let lock = NSLock()
        var results: [Data?] = []
        DispatchQueue.concurrentPerform(iterations: 2) { _ in
            let data = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
            lock.withLock { results.append(data) }
        }
        XCTAssertEqual(results, [alone, alone])
    }
```

- [ ] **Step 1: Write the failing tests.** Add to `EmakiPictureTests`:

```swift
    func testRuleBreakers() throws {
        try assertPictures("eclipse-range", "eclipse-still", "blue-river")
    }
```

- [ ] **Step 2: Run them and see them fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiPictureTests
```

Expected: `testRuleBreakers` FAILS on the mean difference, because the paintings still have their usual colors.

- [ ] **Step 3: Translate** the functions in the table, top to bottom, following the translation rules. Register new files with `ruby scripts/xcode-add.rb Pilgrim <path>`. Then call it from `EmakiPainter.paint`:

```swift
        if let rule = month.rule, rule != .noWalks { stage?.finish(rule) }
```

- [ ] **Step 4: Run the tests again**

Same command. Expected: PASS, with the edge tests too when this task adds one (`-only-testing:UnitTests/EmakiEdgeTests`). If a case misses the limit, open its picture from the test's attachments beside the reference before changing anything. A wrong order of random numbers shows as things in the wrong place; a missed `setAlpha` or `setLineCap` shows as strokes that are too dark or square.

- [ ] **Commit**

```bash
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint the moons that break the rules"
```

### Task 13: Whose mark is this, and how fast

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiOwnerMap.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`, `EmakiCanvas+Land.swift`, `EmakiStage+Water.swift`, and the scenes, to name owners
- Test: `UnitTests/Emaki/EmakiOwnerMapTests.swift`

**Interfaces:**
- Produces: `EmakiPainting { image: CGImage, owners: EmakiOwnerMap }`, `EmakiPainter.painting(_:) -> EmakiPainting?`, `EmakiOwnerMap.owner(x: Double, y: Double) -> EmakiOwner?` with fractions of the page, `enum EmakiOwner: Equatable { case walk(Int), released(Int) }`. Plan 3 uses this for tapping and for lighting one walk.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import Pilgrim

final class EmakiOwnerMapTests: XCTestCase {
    private func owners(_ name: String) throws -> (map: EmakiOwnerMap, month: EmakiMonth) {
        let composition = try EmakiFixtures.composition(name)
        return (try XCTUnwrap(EmakiPainter.painting(composition)).owners, composition.month)
    }

    private func everyOwner(_ map: EmakiOwnerMap) -> [EmakiOwner] {
        (0..<150).flatMap { y in (0..<100).compactMap { x in map.owner(x: (Double(x) + 0.5) / 100, y: (Double(y) + 0.5) / 150) } }
    }

    func testEveryLake_leadsToItsWalk() throws {
        let (map, month) = try owners("lakes")
        let found = everyOwner(map)
        for walk in month.walks { XCTAssertTrue(found.contains(.walk(walk.index)), "walk \(walk.index)") }
    }

    func testReleasedRidges_leadToReleasedWalks() throws {
        let (map, month) = try owners("released-only")
        let found = everyOwner(map)
        XCTAssertFalse(found.isEmpty)
        for owner in found {
            guard case .released(let index) = owner else { return XCTFail("\(owner)") }
            XCTAssertTrue(month.released.indices.contains(index))
        }
    }

    func testEmptySky_belongsToNobody() throws {
        XCTAssertNil(try owners("no-walks").map.owner(x: 0.5, y: 0.1))
    }

    func testOutsideThePage_isNobody() throws {
        let map = try owners("lakes").map
        XCTAssertNil(map.owner(x: -0.1, y: 0.5))
        XCTAssertNil(map.owner(x: 1, y: 1))
    }
}
```

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiOwnerMapTests.swift
```

- [ ] **Step 2: Run it and see it fail**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:UnitTests/EmakiOwnerMapTests
```

Expected: FAIL to build, "cannot find 'EmakiOwnerMap' in scope".

- [ ] **Step 3: Write `EmakiOwnerMap.swift`**

```swift
import Foundation

enum EmakiOwner: Equatable {
    /// Positions in `EmakiMonth.walks` and `EmakiMonth.released`.
    case walk(Int), released(Int)
}

/// Who painted each tenth of the page. Small, because a fingertip is large.
struct EmakiOwnerMap {
    static let columns = 100
    static let rows = 150
    /// 0 is nobody, positive a walk, negative a released walk; both count from one.
    private var cells = [Int16](repeating: 0, count: columns * rows)

    mutating func claim(column: Int, row: Int, for owner: EmakiOwner) {
        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return }
        cells[row * Self.columns + column] = switch owner {
        case .walk(let index): Int16(index + 1)
        case .released(let index): -Int16(index + 1)
        }
    }

    func owner(x: Double, y: Double) -> EmakiOwner? {
        guard x >= 0, x < 1, y >= 0, y < 1 else { return nil }
        let value = Int(cells[Int(y * Double(Self.rows)) * Self.columns + Int(x * Double(Self.columns))])
        if value == 0 { return nil }
        return value > 0 ? .walk(value - 1) : .released(-value - 1)
    }
}
```

Give `EmakiCanvas` a `var owners = EmakiOwnerMap()` and `EmakiRidge` a `var owner: EmakiOwner?`. After painting a ridge, lake or flow that has an owner, claim each 10 × 10 cell whose center is covered: below the crest and above the foot for a ridge, inside the shore for water. Do it in a plain loop after `rows`, never inside it, because rows run at the same time.

Owners by scene, so that every mark is somebody's:

| Scene | Whose |
|---|---|
| High range | Each ridge: the walk it was raised from |
| Lakes, great tree, flock | Each lake or stream: its walk. Far hills: released walks in order |
| River | The river: the longest walk. Bank hills: the other walks in turn |
| Lanterns, gates | Each lantern or gate: its walk |
| Still, reeds, rain, snow, meadow | Rocks, reeds, piers, trees and flowers: walks in turn |

- [ ] **Step 4: Return both from the painter**

```swift
struct EmakiPainting {
    let image: CGImage
    let owners: EmakiOwnerMap
}
```

Rename the body of `paint` to `painting(_:) -> EmakiPainting?` and keep `paint(_:)` as `painting(composition)?.image`.

- [ ] **Step 5: Run all Emaki tests.** Expected: PASS. Pictures must not change, because owners touch no pixels.

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:UnitTests/EmakiPaletteTests -only-testing:UnitTests/EmakiMonthTests -only-testing:UnitTests/EmakiPictureTests \
  -only-testing:UnitTests/EmakiEdgeTests -only-testing:UnitTests/EmakiSVGPathTests -only-testing:UnitTests/EmakiOwnerMapTests
```

- [ ] **Step 6: Time every case on a real phone, in a Release build.** The owner connects an iPhone. This installs a development build and no real walk is needed. The schema is unchanged, but confirm with the owner before installing over their App Store copy, and prefer a phone without their real walks.

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -configuration Release ENABLE_TESTABILITY=YES \
  -destination 'platform=iOS,name=<phone>' -only-testing:UnitTests/EmakiSpeedTests | grep EMAKI
```

`#filePath` points at the Mac, which a phone cannot read. For this run only, copy `UnitTests/Fixtures/Emaki/fixtures.json` into the test bundle through a temporary resources phase, and do not commit it.

Expected: every case under 2 seconds on an iPhone SE (3rd generation). Record phone, slowest case and peak memory at the end of this file. If it is slower, stop and report. The first remedy is painting at 800 × 1200, which needs new reference pictures.

- [ ] **Step 7: Run the full unit suite and lint, then commit**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -skip-testing:ScreenshotTests -skip-testing:UnitTests/NLAssetWarmupTests
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models/Emaki UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj docs/superpowers/plans/2026-12-22-emaki-1-brush.md
git commit -m "feat(emaki): remember whose mark each part of a painting is"
```

## What this plan leaves alone

No screen shows a painting yet, and nothing reads real walks. The app behaves exactly as before. Plan 2 fills `EmakiMonth` from the database, plan 3 puts paintings in front of people.

## Speed results

**Real iPhone: not measured yet.** No phone was connected. Task 13, step 6 is still open, and plan 2 should wait for it.

On the owner's Mac, optimized: all 77 cases take 0.01 to 0.10 seconds. Sixty lakes, the slowest month anyone is likely to have, take 0.44 seconds. Most of the work runs on one core, so a phone's single-core speed decides.

