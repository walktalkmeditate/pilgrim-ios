# Emaki 2 of 3: the month

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn a walker's real walks, old and new, into the values the brush paints, with every past moon decided the first time.

**Architecture:** `EmakiReader` brings walks out of the database as plain `EmakiWalk` values. `EmakiBook` goes through every moon since the first walk, oldest first, and decides scene and visitor, remembering finished moons in an `EmakiLedger`. For one moon it then builds the `EmakiComposition` that plan 1's painter takes. Everything but the reader and the photo library is pure.

**Tech Stack:** Swift 5, CoreStore, Photos, XCTest. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-21-emaki-design.md`

## The three plans

| Plan | Delivers | State |
|---|---|---|
| 1. The brush | A month of values in, a painting out | Built. Phone timing open |
| **2. The month** (this one) | Real walks to values, backfill included | Now |
| 3. The scroll | Caching and purging, stopping when a walk begins, the summary card, the Goshuin page, sharing, accessibility | After plan 2 |

## Already proven

The code below is not a sketch. It was copied out of this document into the branch, run, and taken out again:

| Check | Result |
|---|---|
| The tests of tasks 3 and 8 before their changes | Fail as each step says |
| The whole unit suite with everything in place, in the iOS simulator | 2,065 tests, 0 failures, 43 skipped |
| The 85 reference pictures with task 3's changes, part of that run | Unchanged |
| A real export of 46 full and 234 archived walks, on the owner's Mac | Ten moons decided and painted, seven scenes, no scene twice in a row |
| The same export with every walk archived afterwards | Every finished moon keeps its scene, no shapes left |
| Reading 40 walks of 2,700 points from the database, in the simulator | 0.26 s |
| 2,000 made-up walks, half of them in new places, on a Mac | 2.0 s to decide 80 moons |

Not yet known: these times on a phone.

## Global Constraints

- No database migration, no network, no new dependencies, iOS 18 and later.
- Later walks never change a finished moon. Every comparison uses only walks up to that moon's end.
- Released means released: an archived walk gives date, distance, duration, talking and sitting, and nothing else.
- No coordinates in `EmakiMonth`, `EmakiComposition` or the ledger.
- The app never asks for photo access because of the Emaki, and never downloads a photo.
- Tests use made-up walks only. No real walk enters this repository.
- American English. Comments explain why. SwiftLint passes with no new warnings.
- Every new Swift file is registered with `ruby scripts/xcode-add.rb`, and `project.pbxproj` is committed with it.
- TestFlight builds only on the owner's explicit word.

The tasks run tests with this shell function. Define it once in each new shell:

```bash
t() { xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' "$@"; }
```

## Review Focus

1. **A phone with years of walks before the update.** Every past moon is decided at once and none is missing, including moons without walks. Pinned in task 9.
2. **Archiving a walk from a finished moon.** Its shape goes, the scene stays, and no new animal appears. Pinned in task 9.
3. **Walks imported into a moon that was already decided,** as after moving to a new phone. The moon is decided again. Pinned in task 9.
4. **Few or broken GPS points:** fewer points than the line has steps, impossible places, the date line. Pinned in task 1.
5. **A traveler.** Night, dawn, seasons and blue moons follow the place of the walk, not the phone's time zone. Pinned in tasks 4 and 9.

### Task 1: A walk as numbers and a shape

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiWalk.swift`
- Create: `Pilgrim/Models/Emaki/EmakiLine.swift`
- Create: `Pilgrim/Models/Emaki/EmakiTrail.swift`
- Test: `UnitTests/Emaki/EmakiWalks.swift`
- Test: `UnitTests/Emaki/EmakiLineTests.swift`

**Interfaces:**
- Consumes: `EmakiMath`, `EmakiMark`, and the app's `WeatherCondition`, `ZodiacSystem` and `Hemisphere`
- Produces: `EmakiWalk`, `EmakiWishes(zodiac:hemisphere:)`, `EmakiFix(latitude:longitude:altitude:time:)`, `EmakiLine(_ recorded: [EmakiFix])` (nil when too short) with `route`, `dwell`, `profile`, `trail`; `EmakiTrail.shared(with:) -> Double`. Test helpers `EmakiWalks.day/hour/walk/moon/fixes/circle/straight/loop/line`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiWalks.swift`:

```swift
import Foundation
@testable import Pilgrim

/// Made-up walks for the Emaki tests. The places are in the open sea.
enum EmakiWalks {
    /// A date this many days into a moon.
    static func day(_ day: Double, of moon: Int) -> Date {
        LunationCalendar.lunation(at: moon).start.addingTimeInterval(day * 86_400)
    }

    /// Noon by the sun on that day, moved by `hours`.
    static func hour(_ hours: Double, day: Int, of moon: Int, longitude: Double = 0) -> Date {
        let start = Self.day(Double(day), of: moon).timeIntervalSince1970, midnight = (start / 86_400).rounded(.down) * 86_400
        return Date(timeIntervalSince1970: midnight + (hours - longitude / 15) * 3600)
    }

    static func walk(_ start: Date, latitude: Double? = 40, longitude: Double? = 0, _ change: (inout EmakiWalk) -> Void = { _ in }) -> EmakiWalk {
        var walk = EmakiWalk(id: UUID(), start: start, end: start.addingTimeInterval(3600), km: 3)
        walk.latitude = latitude
        walk.longitude = longitude
        change(&walk)
        return walk
    }

    /// Walks at noon on days 1, 2, 3… of a moon.
    static func moon(_ moon: Int, count: Int, _ change: (inout EmakiWalk, Int) -> Void = { _, _ in }) -> [EmakiWalk] {
        (0..<count).map { index in walk(hour(12, day: 1 + index, of: moon)) { change(&$0, index) } }
    }

    /// Fixes along a line given in meters east and north of a place, one every ten seconds.
    static func fixes(_ meters: [(east: Double, north: Double)], latitude: Double = 40, longitude: Double = 0) -> [EmakiFix] {
        meters.enumerated().map { index, place in
            EmakiFix(
                latitude: latitude + place.north / 111_320,
                longitude: longitude + place.east / 111_320 / cos(latitude * .pi / 180), altitude: 0,
                time: Date(timeIntervalSince1970: 1_800_000_000 + Double(index) * 10))
        }
    }

    static func circle(radius: Double = 300, east: Double = 0, from turn: Double = 0) -> [(east: Double, north: Double)] {
        (0...120).map { step in
            let angle = (Double(step) / 120 + turn) * 2 * .pi
            return (east + cos(angle) * radius, sin(angle) * radius)
        }
    }

    static func straight(_ length: Double = 1000, heading degrees: Double = 0, back: Bool = false) -> [(east: Double, north: Double)] {
        let out = (0...60).map { Double($0) / 60 * length }, all = back ? out + out.reversed() : out
        return all.map { ($0 * cos(degrees * .pi / 180), $0 * sin(degrees * .pi / 180)) }
    }

    static let loop = EmakiLine(fixes(circle()))
    static let line = EmakiLine(fixes(straight()))
}
```

`UnitTests/Emaki/EmakiLineTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiLineTests: XCTestCase {
    func testShortWalks_haveNoLine() {
        XCTAssertNil(EmakiLine([]))
        XCTAssertNil(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(90))))
        XCTAssertNil(EmakiLine(Array(EmakiWalks.fixes(EmakiWalks.straight()).prefix(19))))
    }

    func testRoute_has161PointsAndALongSideOfOne() throws {
        let route = try XCTUnwrap(EmakiWalks.line).route
        XCTAssertEqual(route.count, 161)
        XCTAssertEqual(abs(route[160][0] - route[0][0]), 1, accuracy: 1e-6)
    }

    /// The same walk to the east and to the northwest must look the same.
    func testRoute_losesItsDirection() throws {
        let east = try XCTUnwrap(EmakiWalks.line).route
        let northwest = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(heading: 135)))).route
        XCTAssertEqual(abs(east[0][0]), abs(northwest[0][0]), accuracy: 1e-3)
        XCTAssertEqual(northwest.map { abs($0[1]) }.max() ?? 1, 0, accuracy: 1e-3)
    }

    func testDateLine_isCrossedAndNotCircled() throws {
        let fixes = EmakiWalks.fixes(EmakiWalks.circle(), longitude: 180).map { fix in
            var fix = fix
            if fix.longitude > 180 { fix.longitude -= 360 }
            return fix
        }
        let line = try XCTUnwrap(EmakiLine(fixes))
        XCTAssertGreaterThan((line.route.map { $0[1] }.max() ?? 0) - (line.route.map { $0[1] }.min() ?? 0), 0.9, "still round")
        XCTAssertEqual(line.trail.shared(with: line.trail), 1)
    }

    func testPause_lingersWhereItHappened() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        for index in 31..<fixes.count { fixes[index].time += 600 }
        let dwell = try XCTUnwrap(EmakiLine(fixes)).dwell
        XCTAssertEqual(dwell[80], 4)
        XCTAssertEqual(dwell[20], 1, accuracy: 0.3)
    }

    /// A weak signal leaves fewer fixes than the line has steps.
    func testFewFixes_lingerNowhereOnASteadyWalk() throws {
        let sparse = EmakiWalks.fixes(EmakiWalks.straight()).enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let dwell = try XCTUnwrap(EmakiLine(sparse)).dwell
        for value in dwell { XCTAssertEqual(value, 1, accuracy: 0.1) }
    }

    func testProfile_followsTheHillAndIsNilOnTheFlat() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        XCTAssertNil(try XCTUnwrap(EmakiLine(fixes)).profile)
        for index in fixes.indices { fixes[index].altitude = 100 - abs(Double(index) - 30) }
        let profile = try XCTUnwrap(EmakiLine(fixes)?.profile)
        XCTAssertEqual(profile.count, 65)
        XCTAssertEqual(profile.max(), 1)
        XCTAssertGreaterThan(profile[32], 0.9)
    }

    func testPlacesThatCannotBeReal_areLeftOut() throws {
        var fixes = EmakiWalks.fixes(EmakiWalks.straight())
        fixes[10].latitude = .nan
        fixes[11].longitude = 999
        XCTAssertTrue(try XCTUnwrap(EmakiLine(fixes)).route.joined().allSatisfy(\.isFinite))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiWalks.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiLineTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiLineTests
```

Expected: the build fails with "cannot find 'EmakiLine' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiWalk.swift`:

```swift
import Foundation

/// One walk as the Emaki needs it. Its place on the map stays here: a painting gets only what
/// `EmakiBook` puts into an `EmakiMonth`.
struct EmakiWalk: Equatable, Sendable {
    var id: UUID
    var start, end: Date
    var km = 0.0, climb = 0.0, sitMinutes = 0.0, talkMinutes = 0.0
    /// Archived: only its date, distance, duration, talking and sitting are left.
    var isReleased = false
    /// Where it began.
    var latitude, longitude: Double?
    var condition: WeatherCondition?
    var temperature, humidity, windSpeed: Double?
    var mark: EmakiMark?
    var seekArrivals = 0, waypoints = 0
    var isHonor = false, honorArrival = false
    /// Photo library identifiers, in the order they were taken.
    var photos: [String] = []
    /// Nil when the walk was too short to draw.
    var line: EmakiLine?

    var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// What the walker has chosen in settings.
struct EmakiWishes: Equatable, Sendable {
    /// Nil while Celestial awareness is off.
    var zodiac: ZodiacSystem?
    /// For walks without a location.
    var hemisphere = Hemisphere.northern
}
```

`Pilgrim/Models/Emaki/EmakiLine.swift`:

```swift
import Foundation

/// One recorded place along a walk.
struct EmakiFix: Equatable, Sendable {
    var latitude, longitude, altitude: Double
    var time: Date
}

/// A route turned into a shape that no longer says where it was, and a trail that does.
struct EmakiLine: Equatable, Sendable {
    static let steps = 160

    /// 161 evenly spaced points, turned to the long axis, with the longer side one unit long.
    var route: [[Double]]
    /// How long the walker lingered at each point, around 1.
    var dwell: [Double]
    /// 65 heights from 0 to 1, or nil when the walk was flat or had no altitude.
    var profile: [Double]?
    /// Never leaves the device and never reaches a painting. Only tells whether two walks share a path.
    var trail: EmakiTrail

    /// Nil under 20 points or 100 meters.
    init?(_ recorded: [EmakiFix]) {
        let fixes = recorded.filter { abs($0.latitude) <= 90 && abs($0.longitude) <= 180 }
        guard fixes.count >= 20, let first = fixes.first else { return nil }
        let meters = EmakiTrail.metersPerDegree, narrowing = max(0.01, cos(first.latitude * .pi / 180))
        let places = fixes.map { fix in
            // A walk across the date line continues instead of circling the earth.
            let east = (fix.longitude - first.longitude + 540).truncatingRemainder(dividingBy: 360) - 180
            return SIMD2(east * narrowing * meters, (first.latitude - fix.latitude) * meters)
        }
        var walked = [0.0]
        for (a, b) in zip(places, places.dropFirst()) { walked.append(walked[walked.count - 1] + Self.length(b - a)) }
        let total = walked[walked.count - 1]
        guard total >= 100 else { return nil }

        var points: [SIMD2<Double>] = [], heights: [Double] = [], times: [Double] = [], index = 0
        for step in 0...Self.steps {
            let distance = total * Double(step) / Double(Self.steps)
            while index < places.count - 2, walked[index + 1] < distance { index += 1 }
            let gap = walked[index + 1] - walked[index]
            let share = gap > 0 ? EmakiMath.clamp((distance - walked[index]) / gap) : 0
            points.append(places[index] + (places[index + 1] - places[index]) * share)
            // Between fixes, because a short walk has fewer fixes than steps.
            let a = fixes[index], b = fixes[index + 1]
            heights.append(EmakiMath.mix(a.altitude, b.altitude, share))
            times.append(EmakiMath.mix(a.time.timeIntervalSinceReferenceDate, b.time.timeIntervalSinceReferenceDate, share))
        }
        route = Self.turned(points)
        dwell = Self.lingering(times)
        profile = Self.outline(heights)
        trail = EmakiTrail(fixes)
    }

    private static func length(_ v: SIMD2<Double>) -> Double { (v.x * v.x + v.y * v.y).squareRoot() }

    /// Turning to the long axis loses the compass direction.
    private static func turned(_ points: [SIMD2<Double>]) -> [[Double]] {
        let middle = points.reduce(.zero, +) / Double(points.count), centered = points.map { $0 - middle }
        let xx = centered.reduce(0) { $0 + $1.x * $1.x }, yy = centered.reduce(0) { $0 + $1.y * $1.y }
        let angle = 0.5 * atan2(2 * centered.reduce(0) { $0 + $1.x * $1.y }, xx - yy), c = cos(angle), s = sin(angle)
        let level = centered.map { SIMD2($0.x * c + $0.y * s, $0.y * c - $0.x * s) }
        let across = (level.map(\.x).max() ?? 0) - (level.map(\.x).min() ?? 0)
        let down = (level.map(\.y).max() ?? 0) - (level.map(\.y).min() ?? 0), span = max(across, down)
        return level.map { span > 0 ? [$0.x / span, $0.y / span] : [0, 0] }
    }

    private static func lingering(_ times: [Double]) -> [Double] {
        let spent = times.indices.map { step in
            let before = max(step - 1, 0), after = min(step + 1, times.count - 1)
            return max(0.001, (times[after] - times[before]) / Double(after - before))
        }
        let usual = spent.sorted()[spent.count / 2]
        return spent.map { EmakiMath.clamp($0 / usual, 0.4, 4) }
    }

    private static func outline(_ heights: [Double]) -> [Double]? {
        guard let low = heights.min(), let high = heights.max(), (high - low).isFinite, high - low >= 5 else { return nil }
        return (0...64).map { (heights[$0 * (heights.count - 1) / 64] - low) / (high - low) }
    }
}
```

`Pilgrim/Models/Emaki/EmakiTrail.swift`:

```swift
import Foundation

/// The ground a walk covered, in squares of about 50 meters.
struct EmakiTrail: Equatable, Sendable {
    static let metersPerDegree = 111_320.0
    private static let size = 50.0

    private struct Square: Hashable { var row, column: Int32 }

    private var covered: Set<Square> = []
    /// `covered` and everything within about 50 meters of it.
    private var nearby: Set<Square> = []
    private var south = 90.0, north = -90.0

    init(_ fixes: [EmakiFix]) {
        for (a, b) in zip(fixes, fixes.dropFirst()) {
            var east = b.longitude - a.longitude
            if abs(east) > 180 { east -= east > 0 ? 360 : -360 }
            let up = b.latitude - a.latitude, narrowing = cos(a.latitude * .pi / 180)
            let meters = hypot(up, east * narrowing) * Self.metersPerDegree
            // Fixes far apart are joined, but a lost signal must not draw a thousand squares.
            let steps = Int(min(200, max(1, (meters / 25).rounded(.up))))
            for step in 0..<steps {
                let share = Double(step) / Double(steps)
                cover(latitude: a.latitude + up * share, longitude: a.longitude + east * share)
            }
        }
    }

    private mutating func cover(latitude: Double, longitude: Double) {
        guard covered.insert(Self.square(latitude, longitude)).inserted else { return }
        south = min(south, latitude)
        north = max(north, latitude)
        let up = Self.size / Self.metersPerDegree, across = up / max(0.01, cos(latitude * .pi / 180))
        for row in -1...1 {
            for column in -1...1 {
                nearby.insert(Self.square(latitude + Double(row) * up, longitude + Double(column) * across))
            }
        }
    }

    /// Each row measures its own width, so two walks always use the same squares.
    private static func square(_ latitude: Double, _ longitude: Double) -> Square {
        let row = (latitude * metersPerDegree / size).rounded(.down)
        let width = max(0.01, cos(row * size / metersPerDegree * .pi / 180))
        return Square(row: Int32(row), column: Int32((longitude * metersPerDegree * width / size).rounded(.down)))
    }

    /// The part of each walk that lies along the other, whichever is less. From 0 to 1.
    func shared(with other: EmakiTrail) -> Double {
        guard !covered.isEmpty, !other.covered.isEmpty, south <= other.north + 0.001, other.south <= north + 0.001 else { return 0 }
        let mine = Double(covered.count { other.nearby.contains($0) }) / Double(covered.count)
        guard mine >= 0.6 else { return mine }
        return min(mine, Double(other.covered.count { nearby.contains($0) }) / Double(other.covered.count))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiWalk.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiLine.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiTrail.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiLineTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): turn a recorded walk into a shape without a place"
```

### Task 2: Walks in the same place

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiPlaces.swift`
- Test: `UnitTests/Emaki/EmakiPlacesTests.swift`

**Interfaces:**
- Consumes: `EmakiWalk`, `EmakiTrail.shared(with:)`
- Produces: `EmakiPlaces.numbered(_ walks: [EmakiWalk]) -> [Int?]`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiPlacesTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiPlacesTests: XCTestCase {
    private func walk(_ meters: [(east: Double, north: Double)], latitude: Double = 40, longitude: Double = 0) -> EmakiWalk {
        EmakiWalks.walk(.now) { $0.line = EmakiLine(EmakiWalks.fixes(meters, latitude: latitude, longitude: longitude)) }
    }

    /// Far east, where a degree of longitude is counted in the largest numbers.
    func testSameLoopFromAnotherGate_isTheSamePlace() {
        let walks = [walk(EmakiWalks.circle(), longitude: 139), walk(EmakiWalks.circle(from: 0.4), longitude: 139)]
        XCTAssertEqual(EmakiPlaces.numbered(walks), [0, 0])
    }

    func testOtherSideOfTheStreet_isTheSamePlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.circle()), walk(EmakiWalks.circle(radius: 320))]), [0, 0])
    }

    func testNextNeighborhood_isAnotherPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.circle()), walk(EmakiWalks.circle(east: 500))]), [0, 1])
    }

    /// The short walk lies wholly on the long one, but not the other way around.
    func testPartOfALongWalk_isAnotherPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([walk(EmakiWalks.straight(4000)), walk(EmakiWalks.straight(1000))]), [0, 1])
    }

    func testLaterWalks_neverChangeEarlierNumbers() {
        let walks = [EmakiWalks.circle(), EmakiWalks.straight(), EmakiWalks.circle(), EmakiWalks.circle(east: 900)].map { walk($0) }
        let all = EmakiPlaces.numbered(walks)
        for count in 1...walks.count { XCTAssertEqual(EmakiPlaces.numbered(Array(walks.prefix(count))), Array(all.prefix(count))) }
    }

    func testWalkWithoutALine_hasNoPlace() {
        XCTAssertEqual(EmakiPlaces.numbered([EmakiWalks.walk(.now)]), [nil])
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPlacesTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiPlacesTests
```

Expected: the build fails with "cannot find 'EmakiPlaces' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiPlaces.swift`:

```swift
/// Which walks were in the same place.
enum EmakiPlaces {
    /// A place number for each walk, or nil without a trail. Give walks in order of time: later ones never change the
    /// numbers of earlier ones.
    static func numbered(_ walks: [EmakiWalk]) -> [Int?] {
        var places: [[EmakiTrail]] = []
        return walks.map { walk in
            guard let trail = walk.line?.trail else { return nil }
            let shares = places.map { place in place.map { trail.shared(with: $0) }.max() ?? 0 }
            if let best = shares.indices.max(by: { shares[$0] < shares[$1] }), shares[best] >= 0.6 {
                // The first walks describe a place well enough, and comparing with hundreds would be slow.
                if places[best].count < 6 { places[best].append(trail) }
                return best
            }
            places.append([trail])
            return places.count - 1
        }
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPlaces.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiPlacesTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): know when two walks were in the same place"
```

### Task 3: The painter meets real routes

**Files:**
- Modify: `Pilgrim/Models/Emaki/EmakiMonth.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiScene+Lakes.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiStage+River.swift`
- Test: `UnitTests/Emaki/EmakiRealRouteTests.swift`

**Interfaces:**
- Consumes: `EmakiLine`, `EmakiWalks`, the painter from plan 1
- Produces: `EmakiMonth.Walk.place: Int?`, `EmakiMonth.Walk.isLoop(_ route:) -> Bool`, `EmakiPainter.brush`

Three flaws that real walks showed and made-up months did not: a loop left slightly open became a ring of water, the stream of a walk home lost its bends and ran straight, and three walks in one park made three lakes. All 85 reference pictures stay as they are. After step 4 also run `EmakiPictureTests`, `EmakiEdgeTests` and `EmakiOwnerMapTests`; expected: PASS. Add one line to `docs/superpowers/reference/emaki/README.md`: "The Swift painter paints only the way out of a walk that ends at home, and one lake for each place. The reference does neither; no fixture needs it."

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiRealRouteTests.swift`:

```swift
import XCTest
@testable import Pilgrim

/// Shapes that real walks have and made-up months did not.
final class EmakiRealRouteTests: XCTestCase {
    private func stream(_ meters: [(east: Double, north: Double)], pausedAt step: Int? = nil) throws -> [EmakiRiverPoint] {
        var month = try EmakiFixtures.composition("river").month
        month.walks[0].route = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(meters))).route
        month.walks[0].dwell = (0...160).map { $0 == step ? 2 : 1 }
        let stage = try XCTUnwrap(EmakiStage(month: month, setting: EmakiSetting(horizon: 0.3)))
        return stage.riverPoints(month.walks[0], far: 500, near: 1500, EmakiRiverShape())
    }

    func testLoopThatNearlyCloses_isALoop() throws {
        let open = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(Array(EmakiWalks.circle().prefix(108)))))
        XCTAssertTrue(EmakiMonth.Walk.isLoop(open.route))
        let outAndBack = try XCTUnwrap(EmakiLine(EmakiWalks.fixes(EmakiWalks.straight(back: true))))
        XCTAssertFalse(EmakiMonth.Walk.isLoop(outAndBack.route))
    }

    /// Between two ends in the same place there is no line to follow, and the stream would be dead straight.
    func testStreamOfAWalkHome_keepsItsBends() throws {
        let bowed = (0...120).map { step in
            let along = Double(step <= 60 ? step : 120 - step), side = sin(along / 60 * .pi) * 200
            return (east: along * 16, north: step <= 60 ? side : -side)
        }
        for meters in [bowed, EmakiWalks.circle()] {
            let across = try stream(meters).map(\.x)
            XCTAssertGreaterThan((across.max() ?? 0) - (across.min() ?? 0), 100)
        }
    }

    /// Halfway through a walk out and back is the far end of its stream.
    func testPauseAtTheTurn_widensTheEndOfTheStream() throws {
        let meters = EmakiWalks.straight(back: true)
        let wider = zip(try stream(meters, pausedAt: 80), try stream(meters)).map { $0.halfWidth > $1.halfWidth + 1 }
        XCTAssertGreaterThan(try XCTUnwrap(wider.firstIndex(of: true)), 150)
    }

    func testWalksInOnePlace_shareALake() throws {
        var composition = try EmakiFixtures.composition("lakes")
        let walk = composition.month.walks[0]
        composition.month.walks = (0..<3).map { index in
            var walk = walk
            walk.index = index
            walk.place = 5
            return walk
        }
        let shared = try XCTUnwrap(EmakiPainter.painting(composition))
        composition.month.walks = [walk]
        XCTAssertEqual(shared.image.dataProvider?.data as Data?, EmakiPainter.paint(composition)?.dataProvider?.data as Data?)
        let owners = Set((0..<15_000).compactMap { cell -> Int? in
            guard case .walk(let index)? = shared.owners.owner(x: Double(cell % 100) / 100 + 0.005, y: Double(cell / 100) / 150 + 0.003) else { return nil }
            return index
        })
        XCTAssertEqual(owners, [0, 1, 2])
    }

    func testTheirLake_carriesWhatAnyOfThemEarned() throws {
        var composition = try EmakiFixtures.composition("lakes")
        for index in composition.month.walks.indices { composition.month.walks[index].place = 1 }
        let plain = EmakiPainter.paint(composition)?.dataProvider?.data as Data?
        composition.month.walks[0].mark = .transformative
        XCTAssertNotEqual(EmakiPainter.paint(composition)?.dataProvider?.data as Data?, plain)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiRealRouteTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiRealRouteTests
```

Expected: the build fails with "value of type 'EmakiMonth.Walk' has no member 'place'". To see each behavior fail and not only the build, add the `place` property and the static `isLoop` first with the old limits: four of the five tests must then fail. `testTheirLake_carriesWhatAnyOfThemEarned` passes from the start: it guards against a merge that forgets what one of the walks earned.

- [ ] **Step 3: Implement**

`EmakiMonth.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiMonth.swift b/Pilgrim/Models/Emaki/EmakiMonth.swift
--- a/Pilgrim/Models/Emaki/EmakiMonth.swift
+++ b/Pilgrim/Models/Emaki/EmakiMonth.swift
@@ -40,6 +40,8 @@ struct EmakiMonth: Codable, Equatable {
         var seekArrivals: Int
         var honorArrival: Bool
         var waypoints: Int
+        /// Walks with the same number were in the same place and share one lake. Nil shares with nobody.
+        var place: Int?
     }
 
     struct Released: Codable, Equatable {
@@ -73,14 +75,16 @@ extension EmakiMonth.Walk {
     static let longestRoute = 181
 
     /// Comes back to where it began and goes around something. Out and back along one road does not.
-    var isLoop: Bool {
+    var isLoop: Bool { Self.isLoop(route) }
+
+    static func isLoop(_ route: [[Double]]) -> Bool {
         guard let first = route.first, let last = route.last else { return false }
         let xs = route.map { $0[0] }, ys = route.map { $0[1] }
         let across = (xs.max() ?? 0) - (xs.min() ?? 0), down = (ys.max() ?? 0) - (ys.min() ?? 0), page = across * down
         guard page > 0 else { return false }
         let gap = hypot(last[0] - first[0], last[1] - first[1]) / max(across, down)
         let twiceInside = zip(route, route.dropFirst() + [first]).reduce(0.0) { $0 + $1.0[0] * $1.1[1] - $1.1[0] * $1.0[1] }
-        return gap < 0.2 && abs(twiceInside) / 2 / page > 0.25
+        return gap < 0.35 && abs(twiceInside) / 2 / page > 0.12
     }
 
     fileprivate var isPaintable: Bool {
```

`EmakiPainter.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiPainter.swift b/Pilgrim/Models/Emaki/EmakiPainter.swift
--- a/Pilgrim/Models/Emaki/EmakiPainter.swift
+++ b/Pilgrim/Models/Emaki/EmakiPainter.swift
@@ -9,6 +9,9 @@ struct EmakiPainting {
 /// Turns one moon's values into a picture. Slow enough that callers must
 /// stay off the main thread.
 enum EmakiPainter {
+    /// Raise this with any change that alters a painting. Finished moons remember the brush they were painted with.
+    static let brush = 1
+
     /// Core Graphics smooths edges a little differently when several sheets are drawn on at once,
     /// and the same walks must always give the same picture.
     private static let oneAtATime = NSLock()
```

`EmakiScene+Lakes.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiScene+Lakes.swift b/Pilgrim/Models/Emaki/EmakiScene+Lakes.swift
--- a/Pilgrim/Models/Emaki/EmakiScene+Lakes.swift
+++ b/Pilgrim/Models/Emaki/EmakiScene+Lakes.swift
@@ -1,7 +1,7 @@
 import CoreGraphics
 import Foundation
 
-/// Lake country: every loop walked holds water, with an island of pines.
+/// Lake country: every place walked holds water, with an island of pines.
 extension EmakiPainter {
     static func lakes(_ month: EmakiMonth) -> EmakiStage? {
         guard let stage = EmakiStage(month: month, setting: EmakiSetting(
@@ -24,8 +24,9 @@ extension EmakiPainter {
 
         let phase = r()
         var stand = (x: width / 2, y: height * 0.9, side: facing)
-        for (index, walk) in month.walks.enumerated() {
-            stand = stage.owned(by: walk) { paintWalkedLake(walk, at: index, phase: phase, on: stage) }
+        let waters = waters(of: month.walks)
+        for (index, water) in waters.enumerated() {
+            stand = stage.shared(by: water.walks) { paintWalkedLake(water.lake, at: index, of: waters.count, phase: phase, on: stage) }
         }
         let x = EmakiMath.clamp(stand.x, 60, width - 60)
         stage.place(EmakiSpots(
@@ -35,11 +36,26 @@ extension EmakiPainter {
         return stage
     }
 
+    /// One lake for each place, in the order of its newest walk, with whatever any of its walks earned.
+    private static func waters(of walks: [EmakiMonth.Walk]) -> [(lake: EmakiMonth.Walk, walks: [EmakiMonth.Walk])] {
+        walks.compactMap { newest in
+            guard let place = newest.place else { return (newest, [newest]) }
+            let together = walks.filter { $0.place == place }
+            guard together.last?.index == newest.index else { return nil }
+            var lake = newest
+            lake.km = together.map(\.km).max() ?? newest.km
+            lake.mark = together.last { $0.mark != nil }?.mark
+            lake.seekArrivals = together.map(\.seekArrivals).reduce(0, +)
+            lake.honorArrival = together.contains(where: \.honorArrival)
+            return (lake, together)
+        }
+    }
+
     /// Returns where someone would stand on its shore.
     private static func paintWalkedLake(
-        _ walk: EmakiMonth.Walk, at index: Int, phase: Double, on stage: EmakiStage
+        _ walk: EmakiMonth.Walk, at index: Int, of count: Int, phase: Double, on stage: EmakiStage
     ) -> (x: Double, y: Double, side: Double) {
-        let r = stage.r, count = stage.month.walks.count
+        let r = stage.r
         let far = EmakiMath.clamp(Double(7 - count) / 14, 0, 0.3)
         let along = EmakiMath.mix(far, 1, Double(index) / Double(max(1, count - 1)))
         let q = EmakiMath.clamp(along - (count > 1 ? r() * 0.05 : -0.55)), near = pow(q, 1.25)
```

`EmakiStage+River.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiStage+River.swift b/Pilgrim/Models/Emaki/EmakiStage+River.swift
--- a/Pilgrim/Models/Emaki/EmakiStage+River.swift
+++ b/Pilgrim/Models/Emaki/EmakiStage+River.swift
@@ -11,7 +11,8 @@ struct EmakiRiverShape {
 extension EmakiStage {
     /// The walk's own line, turned so it comes toward you.
     func riverPoints(_ walk: EmakiMonth.Walk, far: Double, near: Double, _ shape: EmakiRiverShape) -> [EmakiRiverPoint] {
-        let line = straightened(walk.route)
+        let route = outward(walk.route), line = straightened(route)
+        let shown = Double(max(1, route.count - 1)) / Double(max(1, walk.route.count - 1))
         let widest = line.map { abs($0.y) }.max() ?? 0, reach = widest == 0 ? 1 : widest
         return line.enumerated().map { index, step in
             let along = EmakiMath.clamp(EmakiMath.mix(EmakiMath.clamp(step.x), Double(index) / 160, 0.72))
@@ -21,12 +22,22 @@ extension EmakiStage {
             // The last steps run off the page, so the stream never ends in view.
             let runoff = index > 150 ? Double(index - 150) * 7 : 0
             // One long rest makes a pool, not a flood.
-            let lingered = walk.dwell.indices.contains(index) ? EmakiMath.clamp(walk.dwell[index], 0.5, 2) : 1
+            let moment = Int((Double(index) * shown).rounded())
+            let lingered = walk.dwell.indices.contains(moment) ? EmakiMath.clamp(walk.dwell[moment], 0.5, 2) : 1
             let width = EmakiMath.mix(shape.farWidth, shape.nearWidth, pow(along, 1.7)) * (0.75 + 0.5 * lingered * 0.6)
             return EmakiRiverPoint(x: middle + bend, y: EmakiMath.mix(far, near, z) + runoff, halfWidth: width)
         }
     }
 
+    /// A walk that ends near where it began has no line from start to end to bend around, so only the way out is painted.
+    private func outward(_ route: [[Double]]) -> [[Double]] {
+        guard let first = route.first, let last = route.last else { return route }
+        let away = route.map { hypot($0[0] - first[0], $0[1] - first[1]) }
+        guard let far = away.indices.max(by: { away[$0] < away[$1] }), far > 0,
+              hypot(last[0] - first[0], last[1] - first[1]) < away[far] * 0.35 else { return route }
+        return Array(route[...far])
+    }
+
     /// The route as 161 smoothed steps: x along the line from start to end, y away from it.
     private func straightened(_ route: [[Double]]) -> [CGPoint] {
         guard let first = route.first, let last = route.last else { return [] }
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiRealRouteTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add docs/superpowers/reference/emaki/README.md Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "fix(emaki): paint walks that end at home, and one lake for one place"
```

### Task 4: The sky over a walk

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiAlmanac.swift`
- Test: `UnitTests/Emaki/EmakiAlmanacTests.swift`

**Interfaces:**
- Consumes: `EmakiWalk`, `LunationCalendar`, `SolarHorizon`, `AstronomicalEvents`, `CelestialCalculator`
- Produces: `EmakiAlmanac` with `night`, `hour(of:at:)`, `sunHeights(_:)`, `dayOfYear(_:longitude:isSouthern:)`, `turningColor(_:)`, `isEclipsed(_:)`, `hasMeteors(_:sun:)`, `isSupermoon(_:)`, `isBlueMoon(_:longitude:)`, `sign(_:_:)`, `element(_:_:)`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiAlmanacTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiAlmanacTests: XCTestCase {
    private func date(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    func testSunHeight_isHighAtNoonAndLowAtMidnight() {
        let walks = [12.0, 0].map { EmakiWalks.walk(EmakiWalks.hour($0, day: 3, of: 330)) }, heights = EmakiAlmanac.sunHeights(walks)
        XCTAssertGreaterThan(heights[0], 20)
        XCTAssertLessThan(heights[1], EmakiAlmanac.night)
    }

    func testWalkWithoutALocation_borrowsTheNearestInTime() {
        let near = EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 330), longitude: 135)
        let far = EmakiWalks.walk(EmakiWalks.hour(12, day: 20, of: 330), longitude: 0)
        let released = EmakiWalks.walk(near.start.addingTimeInterval(86_400), latitude: nil, longitude: nil) { $0.isReleased = true }
        let heights = EmakiAlmanac.sunHeights([near, released, far])
        XCTAssertEqual(heights[1], heights[0], accuracy: 2)
    }

    func testTurningColors_matchTheAssets() throws {
        for marker in [SeasonalMarker.springEquinox, .summerSolstice, .autumnEquinox, .winterSolstice] {
            let color = try XCTUnwrap(marker.uiColor).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            var (red, green, blue) = (CGFloat(0), CGFloat(0), CGFloat(0))
            color.getRed(&red, green: &green, blue: &blue, alpha: nil)
            let expected = [red, green, blue].map { Double(($0 * 255).rounded()) }
            XCTAssertEqual(EmakiAlmanac.turningColor(marker), expected, "\(marker)")
        }
    }

    func testEclipse_onlyWhenTheMoonIsCovered() throws {
        XCTAssertTrue(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2026-03-03T09:00:00Z"))))
        XCTAssertFalse(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2026-03-05T09:00:00Z"))))
        XCTAssertFalse(EmakiAlmanac.isEclipsed(EmakiWalks.walk(try date("2027-02-20T20:00:00Z"))), "penumbral")
    }

    /// Full moons on May 1 and May 31, 2026.
    func testBlueMoon_isTheSecondInOneMonth() throws {
        let may = LunationCalendar.lunation(containing: try date("2026-05-31T09:00:00Z"))
        XCTAssertTrue(EmakiAlmanac.isBlueMoon(may, longitude: 0))
        XCTAssertFalse(EmakiAlmanac.isBlueMoon(LunationCalendar.lunation(at: may.index - 1), longitude: 0))
        XCTAssertFalse(EmakiAlmanac.isBlueMoon(LunationCalendar.lunation(at: may.index + 1), longitude: 0))
    }

    func testMeteors_onlyAtNight() throws {
        let walk = EmakiWalks.walk(try date("2026-08-12T23:00:00Z"))
        XCTAssertTrue(EmakiAlmanac.hasMeteors(walk, sun: -20))
        XCTAssertFalse(EmakiAlmanac.hasMeteors(walk, sun: 20))
    }

    func testSouthernSeason_isHalfAYearAway() {
        let moon = LunationCalendar.lunation(at: 330)
        let north = EmakiAlmanac.dayOfYear(moon, longitude: 0, isSouthern: false)
        let south = EmakiAlmanac.dayOfYear(moon, longitude: 0, isSouthern: true)
        XCTAssertEqual(abs(north - south), 182, accuracy: 2)
    }

    /// Two half years are not quite a year, and every day must stay on the calendar.
    func testDayOfYear_staysInTheYear() {
        for index in 320..<345 {
            for isSouthern in [false, true] {
                let day = EmakiAlmanac.dayOfYear(LunationCalendar.lunation(at: index), longitude: 179, isSouthern: isSouthern)
                XCTAssertTrue((1...366).contains(day))
            }
        }
    }

    /// The full moon stands opposite the sun: in Cancer or Leo while the sun is in Capricorn.
    func testSign_isWhereTheFullMoonStands() throws {
        let january = LunationCalendar.lunation(containing: try date("2027-01-15T00:00:00Z"))
        let sign = try XCTUnwrap(EmakiAlmanac.sign(january, .tropical))
        XCTAssertTrue([.cancer, .leo].contains(sign), "\(sign)")
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiAlmanacTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiAlmanacTests
```

Expected: the build fails with "cannot find 'EmakiAlmanac' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiAlmanac.swift`:

```swift
import CoreLocation
import Foundation

/// The sky over a walk. Days and nights follow the sun where the walk was, not the phone's time zone,
/// so traveling never repaints a finished moon.
enum EmakiAlmanac {
    static let night = -6.0

    static func calendar(at longitude: Double?) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: Int(((longitude ?? 0) / 15).rounded()) * 3600) ?? .gmt
        return calendar
    }

    /// Hours since local midnight by the sun, 0 to 24.
    static func hour(of date: Date, at longitude: Double) -> Double {
        let hours = date.timeIntervalSince1970 / 3600 + longitude / 15, left = hours.truncatingRemainder(dividingBy: 24)
        return left < 0 ? left + 24 : left
    }

    /// Height of the sun halfway through each walk. A walk without a location borrows the nearest one in time.
    static func sunHeights(_ walks: [EmakiWalk]) -> [Double] {
        let placed = walks.filter { $0.latitude != nil && $0.longitude != nil }
        return walks.map { walk in
            let nearest = placed.min { abs($0.start.timeIntervalSince(walk.start)) < abs($1.start.timeIntervalSince(walk.start)) }
            guard let latitude = walk.latitude ?? nearest?.latitude, let longitude = walk.longitude ?? nearest?.longitude else {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: walk.middle)
                let hour = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
                return 45 * sin((hour - 6) / 12 * .pi)
            }
            return SolarHorizon.solarAltitude(date: walk.middle, latitude: latitude, longitude: longitude)
        }
    }

    /// Day of the year at full moon. In the south it is moved by half a year, to give the season there.
    static func dayOfYear(_ lunation: Lunation, longitude: Double?, isSouthern: Bool) -> Double {
        let day = Double(calendar(at: longitude).ordinality(of: .day, in: .year, for: lunation.fullMoon) ?? 1)
        return isSouthern ? (day + 182).truncatingRemainder(dividingBy: 365) + 1 : day
    }

    /// The app's own colors for the solstices and equinoxes, as in the asset catalog in light mode.
    static func turningColor(_ marker: SeasonalMarker) -> [Double]? {
        switch marker {
        case .springEquinox: [116, 180, 149]
        case .summerSolstice: [201, 166, 70]
        case .autumnEquinox: [139, 68, 85]
        case .winterSolstice: [35, 119, 164]
        default: nil
        }
    }

    static func isEclipsed(_ walk: EmakiWalk) -> Bool {
        AstronomicalEvents.eclipse(on: walk.start, calendar: calendar(at: walk.longitude)).map { $0.type != .penumbral } ?? false
    }

    static func hasMeteors(_ walk: EmakiWalk, sun: Double) -> Bool {
        sun < night && AstronomicalEvents.meteorShower(on: walk.start, calendar: calendar(at: walk.longitude)) != nil
    }

    static func isSupermoon(_ lunation: Lunation) -> Bool {
        AstronomicalEvents.supermoon(near: lunation.fullMoon, calendar: calendar(at: nil)) != nil
    }

    /// The second full moon in one calendar month.
    static func isBlueMoon(_ lunation: Lunation, longitude: Double?) -> Bool {
        let before = LunationCalendar.lunation(at: lunation.index - 1).fullMoon
        return calendar(at: longitude).isDate(before, equalTo: lunation.fullMoon, toGranularity: .month)
    }

    /// The sign the full moon stands in.
    static func sign(_ lunation: Lunation, _ system: ZodiacSystem) -> EmakiSign? {
        let moon = CelestialCalculator.snapshot(for: lunation.fullMoon, system: system).positions.first { $0.planet == .moon }
        let sign = system == .tropical ? moon?.tropical.sign : moon?.sidereal.sign
        return sign.flatMap { EmakiSign.allCases.indices.contains($0.rawValue) ? EmakiSign.allCases[$0.rawValue] : nil }
    }

    /// The element most often strongest over these walks.
    static func element(_ walks: [EmakiWalk], _ system: ZodiacSystem) -> EmakiElement? {
        var totals: [ZodiacSign.Element: Int] = [:]
        for walk in walks {
            totals.merge(CelestialCalculator.snapshot(for: walk.start, system: system).elementBalance.counts, uniquingKeysWith: +)
        }
        let order = ZodiacSign.Element.allCases
        guard let most = totals.values.max(), let strongest = order.first(where: { totals[$0] == most }) else { return nil }
        return EmakiElement(rawValue: strongest.rawValue)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiAlmanac.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiAlmanacTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): read the sky where each walk was"
```

### Task 5: Which scene a moon calls for

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiSceneChoice.swift`
- Test: `UnitTests/Emaki/EmakiSceneChoiceTests.swift`

**Interfaces:**
- Consumes: `EmakiWalk`, `EmakiAlmanac.sunHeights`, `EmakiMonth.Walk.isLoop(_:)`
- Produces: `EmakiAmounts(_ walks:suns:)`, `EmakiAmounts.scene(after:last:) -> EmakiSceneKind`, `EmakiWalk.isLoop`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiSceneChoiceTests.swift`:

```swift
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
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiSceneChoiceTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiSceneChoiceTests
```

Expected: the build fails with "cannot find 'EmakiAmounts' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiSceneChoice.swift`:

```swift
import Foundation

/// How much of each thing a moon holds, and which scene that calls for.
struct EmakiAmounts: Equatable, Sendable {
    /// In the order that breaks ties.
    private static let scenes: [EmakiSceneKind] = [
        .range, .lakes, .river, .lanterns, .tree, .still, .reeds, .rain, .snow, .meadow, .gates, .flock
    ]
    /// Less than this is not enough for the scene.
    private static let least: [EmakiSceneKind: Double] = [
        .range: 12, .lakes: 2, .river: 4, .lanterns: 0.35, .tree: 0.24, .still: 20,
        .reeds: 0.15, .rain: 0.25, .snow: 0.15, .meadow: 4, .gates: 1, .flock: 60
    ]

    private var amounts: [EmakiSceneKind: Double]

    /// Released walks raise mountains and hang lanterns. They cannot paint a flock or still water, so they do not call for them.
    init(_ walks: [EmakiWalk], suns: [Double]) {
        let kept = walks.filter { !$0.isReleased }, all = Double(max(1, walks.count)), count = Double(max(1, kept.count))
        func share(_ conditions: Set<WeatherCondition>) -> Double {
            Double(kept.count { $0.condition.map(conditions.contains) ?? false }) / count
        }
        let climb = kept.map(\.climb).max() ?? 0
        amounts = [
            .range: Double(walks.count - kept.count) * 0.6 + climb * 0.25,
            .lakes: Double(kept.count { $0.isLoop }),
            .river: kept.filter { $0.line != nil && !$0.isLoop }.map(\.km).reduce(0, +),
            .lanterns: Double(suns.count { $0 < EmakiAlmanac.night }) / all,
            .tree: 1 / (1 + Double(kept.count)),
            .still: kept.map(\.sitMinutes).reduce(0, +),
            .reeds: share([.wind]),
            .rain: share([.lightRain, .heavyRain, .thunderstorm]),
            .snow: share([.snow]),
            .meadow: Double(kept.map(\.photos.count).reduce(0, +)),
            .gates: Double(kept.count { $0.isHonor }),
            .flock: kept.map(\.talkMinutes).reduce(0, +)
        ]
    }

    /// - Parameters:
    ///   - earlier: The moons before this one that had walks.
    ///   - last: Their scenes, the newest at the end.
    func scene(after earlier: [EmakiAmounts], last: [EmakiSceneKind]) -> EmakiSceneKind {
        let recent = last.suffix(3).dropLast()
        var best = (scene: EmakiSceneKind.tree, score: 0.0), tree = 0.0
        for scene in Self.scenes where scene != last.last {
            let amount = amounts[scene] ?? 0, least = Self.least[scene] ?? 0
            guard amount >= least else { continue }
            // Two moons at the minimum steady the comparison while there is little history.
            let past = earlier.map { $0.amounts[scene] ?? 0 }.reduce(0, +)
            let score = amount * Double(earlier.count + 2) / (past + least * 2) * (recent.contains(scene) ? 0.8 : 1)
            if scene == .tree { tree = score } else if score > best.score { best = (scene, score) }
        }
        // The tree is for moons when nothing stands out.
        return best.score < 1 && tree >= best.score ? .tree : best.scene
    }
}

extension EmakiWalk {
    var isLoop: Bool { line.map { EmakiMonth.Walk.isLoop($0.route) } ?? false }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiSceneChoice.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiSceneChoiceTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): choose the scene from what is unusual for this walker"
```

### Task 6: Who visits

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiVisitorChoice.swift`
- Test: `UnitTests/Emaki/EmakiVisitorChoiceTests.swift`

**Interfaces:**
- Consumes: `EmakiWalk`, `EmakiAlmanac`
- Produces: `EmakiVisitorChoice.visitor(_ walks:suns:from:) -> (visitor: EmakiVisitor, walk: Int)?`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiVisitorChoiceTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiVisitorChoiceTests: XCTestCase {
    /// Twelve plain walks in one moon, then one in the next.
    private func visitor(history: Int = 12, _ change: @escaping (inout EmakiWalk) -> Void) -> EmakiVisitor? {
        let earlier = EmakiWalks.moon(329, count: history) { walk, _ in
            walk.sitMinutes = 10
            walk.talkMinutes = 10
            walk.climb = 50
            walk.windSpeed = 6
            walk.temperature = 15
        }
        let walks = earlier + [EmakiWalks.walk(EmakiWalks.hour(12, day: 2, of: 330), change)]
        return EmakiVisitorChoice.visitor(walks, suns: EmakiAlmanac.sunHeights(walks), from: history)?.visitor
    }

    private func at(_ hour: Double) -> (inout EmakiWalk) -> Void {
        { walk in
            walk.start = EmakiWalks.hour(hour, day: 2, of: 330)
            walk.end = walk.start.addingTimeInterval(1800)
        }
    }

    func testEachVisitor_comesForItsOwnWalk() {
        XCTAssertEqual(visitor(at(23)), .owl)
        XCTAssertEqual(visitor(at(1)), .owl)
        XCTAssertEqual(visitor(at(5)), .hare)
        XCTAssertEqual(visitor { $0.sitMinutes = 40 }, .crane)
        XCTAssertEqual(visitor { $0.km = 12 }, .goose)
        XCTAssertEqual(visitor { $0.climb = 400 }, .goat)
        XCTAssertEqual(visitor { $0.talkMinutes = 45 }, .crow)
        XCTAssertEqual(visitor { $0.condition = .lightRain }, .frog)
        XCTAssertEqual(visitor { $0.condition = .snow }, .fox)
        XCTAssertEqual(visitor { $0.windSpeed = 14 }, .kite)
        XCTAssertEqual(visitor { $0.temperature = 36 }, .dragonfly)
        XCTAssertEqual(visitor { $0.temperature = -8 }, .deer)
        XCTAssertEqual(visitor { $0.latitude = 48 }, .turtle)
    }

    func testOrdinaryWalk_bringsNobody() {
        XCTAssertNil(visitor { $0.sitMinutes = 10 })
    }

    func testFirstTenWalks_bringNobody() {
        XCTAssertNil(visitor(history: 9) { $0.km = 12 })
        XCTAssertEqual(visitor(history: 10) { $0.km = 12 }, .goose)
    }

    func testReleasedWalk_bringsNobody() {
        XCTAssertNil(visitor { walk in
            walk.km = 12
            walk.isReleased = true
        })
    }

    func testTheMostUnusual_wins() {
        XCTAssertEqual(visitor { walk in
            walk.km = 4
            walk.talkMinutes = 60
        }, .crow)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiVisitorChoiceTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiVisitorChoiceTests
```

Expected: the build fails with "cannot find 'EmakiVisitorChoice' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiVisitorChoice.swift`:

```swift
import CoreLocation
import Foundation

/// The animal that comes for the month's most unusual walk.
enum EmakiVisitorChoice {
    static let fewestWalks = 10

    private struct Measure {
        let visitor: EmakiVisitor
        /// Smaller amounts are never unusual.
        let least: Double
        /// Nil when the walk has nothing to measure.
        let amount: (EmakiWalk, _ sun: Double) -> Double?
    }

    private static let measures = [
        Measure(visitor: .owl, least: 1) { walk, sun in
            guard sun < EmakiAlmanac.night, let longitude = walk.longitude else { return nil }
            // Nights run from noon to noon, so 1 a.m. is later than 11 p.m.
            let late = (EmakiAlmanac.hour(of: walk.start, at: longitude) + 12).truncatingRemainder(dividingBy: 24)
            return late < 15 ? late : nil
        },
        Measure(visitor: .hare, least: 1) { walk, _ in
            guard let longitude = walk.longitude else { return nil }
            let hour = EmakiAlmanac.hour(of: walk.start, at: longitude)
            return (3..<8).contains(hour) ? 9 - hour : nil
        },
        Measure(visitor: .crane, least: 5) { walk, _ in walk.sitMinutes },
        Measure(visitor: .goose, least: 2) { walk, _ in walk.km },
        Measure(visitor: .goat, least: 30) { walk, _ in walk.climb },
        Measure(visitor: .crow, least: 5) { walk, _ in walk.talkMinutes },
        Measure(visitor: .frog, least: 1) { walk, _ in
            switch walk.condition {
            case .lightRain: 1
            case .heavyRain: 2
            case .thunderstorm: 3
            default: nil
            }
        },
        Measure(visitor: .fox, least: 1) { walk, _ in walk.condition == .snow ? 1 : nil },
        Measure(visitor: .kite, least: 5) { walk, _ in walk.windSpeed },
        // Counted from where heat and cold begin to be felt, so that they can be compared by proportion.
        Measure(visitor: .dragonfly, least: 5) { walk, _ in walk.temperature.map { $0 - 20 } },
        Measure(visitor: .deer, least: 5) { walk, _ in walk.temperature.map { 10 - $0 } }
    ]

    /// `walks` and `suns` run from the walker's first walk to the last one of the moon; the moon's own begin at `first`.
    static func visitor(_ walks: [EmakiWalk], suns: [Double], from first: Int) -> (visitor: EmakiVisitor, walk: Int)? {
        var records = [Double?](repeating: nil, count: measures.count), best: (visitor: EmakiVisitor, walk: Int)?, strongest = 1.0
        func offer(_ visitor: EmakiVisitor, _ walk: Int, _ strength: Double) {
            if strength > strongest { (best, strongest) = ((visitor, walk), strength) }
        }
        for (index, walk) in walks.enumerated() {
            let mayBring = index >= first && index >= fewestWalks && !walk.isReleased
            for (number, measure) in measures.enumerated() {
                guard let amount = measure.amount(walk, suns[index]), amount >= measure.least else { continue }
                // The first of its kind counts as half again as much as nothing.
                if mayBring { offer(measure.visitor, index, records[number].map { amount / $0 } ?? 1.5) }
                records[number] = max(records[number] ?? amount, amount)
            }
            if mayBring, let far = distanceToNearest(walk, among: walks[..<index]), far > 50 { offer(.turtle, index, far / 50) }
        }
        return best
    }

    private static func distanceToNearest(_ walk: EmakiWalk, among earlier: ArraySlice<EmakiWalk>) -> Double? {
        guard let here = walk.place else { return nil }
        return earlier.compactMap(\.place).map { here.distance(from: $0) / 1000 }.min()
    }
}

private extension EmakiWalk {
    var place: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiVisitorChoice.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiVisitorChoiceTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): send an animal for the most unusual walk"
```

### Task 7: Three accents at most

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiAccent.swift`
- Test: `UnitTests/Emaki/EmakiAccentTests.swift`

**Interfaces:**
- Consumes: `EmakiMonth`
- Produces: `EmakiAccent.due(in:scene:)`, `EmakiAccent.kept(_:seen:)`, `EmakiMonth.without(_:)`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiAccentTests.swift`:

```swift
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
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiAccentTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiAccentTests
```

Expected: the build fails with "cannot find 'EmakiAccent' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiAccent.swift`:

```swift
import Foundation

/// The things a painting may hold only three of.
enum EmakiAccent: CaseIterable {
    case visitor, gold, redTree, blossom, gate, flock, meteors

    static let most = 3

    /// What a scene is made of does not count.
    static func due(in month: EmakiMonth, scene: EmakiSceneKind) -> Set<EmakiAccent> {
        var due: Set<EmakiAccent> = []
        if month.visitor != nil { due.insert(.visitor) }
        if month.meteors { due.insert(.meteors) }
        for walk in month.walks {
            if walk.mark == .extraordinary { due.insert(.gold) }
            if walk.mark == .transformative { due.insert(.redTree) }
            if walk.seekArrivals > 0 { due.insert(.blossom) }
            if walk.honorArrival, scene != .gates { due.insert(.gate) }
            if walk.talkMinutes > 30, scene != .flock { due.insert(.flock) }
        }
        return due
    }

    /// Keeps the three that were due in the fewest moons so far.
    static func kept(_ due: Set<EmakiAccent>, seen: [EmakiAccent: Int]) -> Set<EmakiAccent> {
        let rarest = allCases.filter(due.contains).enumerated().sorted {
            (seen[$0.element] ?? 0, $0.offset) < (seen[$1.element] ?? 0, $1.offset)
        }
        return Set(rarest.prefix(most).map(\.element))
    }
}

extension EmakiMonth {
    func without(_ accents: Set<EmakiAccent>) -> EmakiMonth {
        var month = self
        if accents.contains(.visitor) { month.visitor = nil }
        if accents.contains(.meteors) { month.meteors = false }
        for index in month.walks.indices {
            if accents.contains(.gold), walks[index].mark == .extraordinary { month.walks[index].mark = nil }
            if accents.contains(.redTree), walks[index].mark == .transformative { month.walks[index].mark = nil }
            if accents.contains(.blossom) { month.walks[index].seekArrivals = 0 }
            if accents.contains(.gate) { month.walks[index].honorArrival = false }
            // Up to 30 minutes stays a few birds.
            if accents.contains(.flock) { month.walks[index].talkMinutes = min(30, walks[index].talkMinutes) }
        }
        return month
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiAccent.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiAccentTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): keep only the three rarest accents"
```

### Task 8: Remembering finished moons

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiLedger.swift`
- Modify: `Pilgrim/Models/Data/DataManager.swift`
- Test: `UnitTests/Emaki/EmakiLedgerTests.swift`

**Interfaces:**
- Consumes: `EmakiSceneKind`, `EmakiVisitor`
- Produces: `EmakiLedger` (subscript by lunation index, `Entry(scene:visitor:walks:brush:)`), `EmakiLedgerFile(url:)` with `read()`, `write(_:)`, `delete()`, `standard`; `DataManager.emakiLedgerFile`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiLedgerTests.swift`:

```swift
import CoreStore
import XCTest
@testable import Pilgrim

final class EmakiLedgerTests: XCTestCase {
    private var file: EmakiLedgerFile!

    override func setUp() {
        file = EmakiLedgerFile(url: .temporaryDirectory.appending(path: "emaki-\(UUID().uuidString)/ledger.json"))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }

    private var sample: EmakiLedger {
        var ledger = EmakiLedger()
        ledger[330] = .init(scene: .lakes, visitor: .owl, walks: 7, brush: 1)
        return ledger
    }

    func testWrittenLedger_readsBack() throws {
        try file.write(sample)
        XCTAssertEqual(file.read(), sample)
    }

    func testMissingOrDamagedFile_isAnEmptyLedger() throws {
        XCTAssertEqual(file.read(), EmakiLedger())
        try file.write(sample)
        try Data("not a ledger".utf8).write(to: file.url)
        XCTAssertEqual(file.read(), EmakiLedger())
    }

    func testDelete_removesTheFileAndForgivesAMissingOne() throws {
        try file.write(sample)
        try file.delete()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        XCTAssertNoThrow(try file.delete())
    }

    func testDeletingEverything_deletesTheLedger() throws {
        let stack = DataManager.dataStack, standard = DataManager.emakiLedgerFile, emptied = expectation(description: "deleted")
        defer { (DataManager.dataStack, DataManager.emakiLedgerFile) = (stack, standard) }
        DataManager.dataStack = DataStack(PilgrimV7.schema)
        try DataManager.dataStack.addStorageAndWait(InMemoryStore())
        DataManager.emakiLedgerFile = file
        try file.write(sample)
        DataManager.deleteAll { success, _ in
            XCTAssertTrue(success)
            emptied.fulfill()
        }
        wait(for: [emptied], timeout: 5)
        XCTAssertEqual(file.read(), EmakiLedger())
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiLedgerTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiLedgerTests -only-testing:UnitTests/DataManagerThreadsDeletionTests
```

Expected: the build fails with "cannot find 'EmakiLedgerFile' in scope". After adding only `EmakiLedger.swift` and the property in `DataManager`, `testDeletingEverything_deletesTheLedger` must still fail.

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiLedger.swift`:

```swift
import Foundation

/// What was decided when each moon ended, so that archiving a walk later never turns its painting into a different one.
/// Holds no route, place, date or text.
struct EmakiLedger: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var scene: EmakiSceneKind
        var visitor: EmakiVisitor?
        /// More walks than this means some were imported since, and the moon is decided again.
        var walks: Int
        var brush: Int
    }

    /// By lunation index.
    private(set) var entries: [Int: Entry] = [:]

    subscript(moon: Int) -> Entry? {
        get { entries[moon] }
        set { entries[moon] = newValue }
    }
}

/// Keeps the ledger on disk. A missing or damaged file is the same as an empty one: the moons are decided again.
struct EmakiLedgerFile: Sendable {
    let url: URL

    static let standard = EmakiLedgerFile(url: URL.applicationSupportDirectory.appending(path: "emaki-ledger.json"))

    func read() -> EmakiLedger {
        guard let data = try? Data(contentsOf: url) else { return EmakiLedger() }
        return (try? JSONDecoder().decode(EmakiLedger.self, from: data)) ?? EmakiLedger()
    }

    func write(_ ledger: EmakiLedger) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
    }

    func delete() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
```

`DataManager.swift`:

```diff
diff --git a/Pilgrim/Models/Data/DataManager.swift b/Pilgrim/Models/Data/DataManager.swift
--- a/Pilgrim/Models/Data/DataManager.swift
+++ b/Pilgrim/Models/Data/DataManager.swift
@@ -29,6 +29,9 @@ struct DataManager {
     /// Injection seam for tests; production always uses the shared store.
     static var transcriptContextStore: TranscriptContextStore = .shared
 
+    /// Overridden by tests.
+    static var emakiLedgerFile = EmakiLedgerFile.standard
+
     // MARK: - Database setup
 
     /// static optional instance of the local storage holding the walk data
@@ -852,6 +855,11 @@ struct DataManager {
                 transcriptContextStore.insertTombstones(for: allRecordingUUIDs)
                 transcriptContextStore.deleteAll()
                 UserPreferences.clearArchivedRegistry()
+                do {
+                    try emakiLedgerFile.delete()
+                } catch {
+                    print("[DataManager] Failed to delete the Emaki ledger: \(error)")
+                }
                 UserDefaults.standard.removeObject(forKey: ThreadsDossierBuilder.moonLineDefaultsKey)
                 completion(true, nil)
             case .failure(let error):
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiLedger.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiLedgerTests -only-testing:UnitTests/DataManagerThreadsDeletionTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): remember what each finished moon became"
```

### Task 9: Every moon since the first walk

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiBook.swift`
- Test: `UnitTests/Emaki/EmakiBookTests.swift`

**Interfaces:**
- Consumes: everything from tasks 1 to 8
- Produces: `EmakiBook(_ walks:ledger:wishes:now:)` with `leaves: [Leaf]` (`moon`, `scene`, `visitor`, `range`, `isFinished`), `ledger`, `composition(of:colors:) -> EmakiComposition`, `people(of:) -> (kept:released:)`. Plan 3 calls these

This is the backfill. Making a book decides every moon that has ended and is not in the ledger yet. The caller writes `book.ledger` back when it differs from the one it gave. Painting is separate and happens one moon at a time.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiBookTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiBookTests: XCTestCase {
    private func book(_ walks: [EmakiWalk], ledger: EmakiLedger = .init(), zodiac: ZodiacSystem? = nil, now moon: Int) -> EmakiBook {
        EmakiBook(walks, ledger: ledger, wishes: EmakiWishes(zodiac: zodiac), now: EmakiWalks.day(28, of: moon))
    }

    private func compositions(_ book: EmakiBook, before moon: Int = .max) -> [EmakiComposition] {
        book.leaves.filter { $0.moon < moon }.map { book.composition(of: $0) { _ in [[214, 78, 62]] } }
    }

    /// A year of varied walks, moons 320 to 331.
    private var year: [EmakiWalk] {
        (320..<332).flatMap { moon in
            EmakiWalks.moon(moon, count: 1 + moon * 7 % 9) { walk, index in
                walk.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line
                walk.km = Double(3 + (index + moon) % 5)
                walk.talkMinutes = Double((index * moon) % 50)
                walk.climb = Double((index * 31 + moon * 17) % 160)
                walk.photos = index % 3 == 0 ? ["photo"] : []
                walk.temperature = Double(moon % 12 * 3)
                walk.mark = index == 1 ? .extraordinary : nil
            }
        }
    }

    // MARK: - Every moon since the first walk

    func testEveryMoonSinceTheFirstWalk_hasALeaf() {
        let walks = EmakiWalks.moon(320, count: 3) + EmakiWalks.moon(323, count: 2), book = book(walks, now: 325)
        XCTAssertEqual(book.leaves.map(\.moon), Array(320...325))
        XCTAssertEqual(book.leaves.map(\.range.count), [3, 0, 0, 2, 0, 0])
        XCTAssertEqual(book.leaves.map(\.isFinished), [true, true, true, true, true, false])
        XCTAssertEqual(compositions(book).map { $0.month.rule == .noWalks }, [false, true, true, false, true, true])
    }

    func testNoWalks_isAnEmptyBook() {
        XCTAssertTrue(book([], now: 330).leaves.isEmpty)
    }

    func testFinishedMoons_areWrittenIntoTheLedgerAtOnce() {
        XCTAssertEqual(book(year, now: 331).ledger.entries.keys.sorted(), Array(320...330))
    }

    func testWalkOverTheNewMoon_belongsToTheMoonItBeganIn() {
        let walk = EmakiWalks.walk(LunationCalendar.lunation(at: 330).end.addingTimeInterval(-600))
        XCTAssertEqual(book([walk], now: 331).leaves.map(\.range.count), [1, 0])
    }

    func testNeighboringMoons_neverShareAScene() {
        let scenes = book(year, now: 331).leaves.map(\.scene)
        for (a, b) in zip(scenes, scenes.dropFirst()) where a != .tree { XCTAssertNotEqual(a, b) }
        XCTAssertGreaterThan(Set(scenes).count, 3)
    }

    // MARK: - What later changes may do

    func testLaterWalks_neverChangeAFinishedMoon() {
        let early = year.filter { $0.start < EmakiWalks.day(0, of: 327) }
        let before = compositions(book(early, zodiac: .tropical, now: 327), before: 327)
        XCTAssertEqual(before, compositions(book(year, zodiac: .tropical, now: 331), before: 327))
    }

    func testPhoneInAnotherTimeZone_paintsTheSameMoons() throws {
        let home = NSTimeZone.default, walks = year
        defer { NSTimeZone.default = home }
        let painted = try ["Pacific/Honolulu", "Pacific/Auckland"].map { name in
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: name))
            return compositions(book(walks, zodiac: .tropical, now: 331))
        }
        XCTAssertEqual(painted[0], painted[1])
    }

    func testArchivedWalk_leavesNoShapeAndTheSameScene() throws {
        let walks = year, before = book(walks, now: 332)
        let archived = walks.map { EmakiWalk(id: $0.id, start: $0.start, end: $0.end, km: $0.km, talkMinutes: $0.talkMinutes, isReleased: true) }
        let after = book(archived, ledger: before.ledger, now: 332)
        XCTAssertEqual(after.leaves.dropLast().map(\.scene), before.leaves.dropLast().map(\.scene))
        for composition in compositions(after) {
            XCTAssertTrue(composition.month.walks.isEmpty)
            XCTAssertNil(composition.month.visitor)
            XCTAssertEqual(composition.month.visits, 0)
        }
    }

    func testArchivingAnEarlierWalk_bringsNoNewVisitor() {
        // The longest sit of all comes first, so moon 321 has no visitor.
        let walks = EmakiWalks.moon(320, count: 12) { walk, index in walk.sitMinutes = index == 0 ? 90 : 5 }
            + EmakiWalks.moon(321, count: 1) { walk, _ in walk.sitMinutes = 40 }
        let before = book(walks, now: 322)
        XCTAssertNil(before.leaves[1].visitor)
        XCTAssertEqual(book(Array(walks.dropFirst()), ledger: before.ledger, now: 322).leaves[1].visitor, nil)
    }

    func testImportedWalks_decideTheirMoonAgain() {
        let few = EmakiWalks.moon(320, count: 1), before = book(few, now: 321)
        XCTAssertEqual(before.leaves[0].scene, .tree)
        let more = few + EmakiWalks.moon(320, count: 6) { walk, _ in walk.talkMinutes = 40 }
        let after = book(more, ledger: before.ledger, now: 321)
        XCTAssertEqual(after.leaves[0].scene, .flock)
        XCTAssertEqual(after.ledger[320]?.walks, 7)
    }

    // MARK: - What a painting is told

    func testReturningLake_countsVisitsUpToThatMoon() {
        let walks = (320..<323).flatMap { EmakiWalks.moon($0, count: 3) { walk, index in walk.line = index < 2 ? EmakiWalks.loop : EmakiWalks.line } }
        let months = compositions(book(walks, now: 322)).map(\.month)
        XCTAssertEqual(months.map(\.visits), [2, 4, 6])
        XCTAssertEqual(months.map(\.returningWalk), [1, 1, 1])
        XCTAssertEqual(months[0].walks[0].place, months[0].walks[1].place)
    }

    func testZodiac_onlyWhenWished() {
        let walks = EmakiWalks.moon(330, count: 2)
        let without = compositions(book(walks, now: 330))[0].month, with = compositions(book(walks, zodiac: .sidereal, now: 330))[0].month
        XCTAssertNil(without.sign)
        XCTAssertNil(without.element)
        XCTAssertNotNil(with.sign)
        XCTAssertNotNil(with.element)
    }

    func testAtMostThreeAccents() {
        let walks = EmakiWalks.moon(329, count: 12) + EmakiWalks.moon(330, count: 5) { walk, index in
            walk.line = EmakiWalks.loop
            walk.mark = index == 0 ? .extraordinary : .transformative
            walk.seekArrivals = 1
            walk.honorArrival = true
            walk.km = 30
        }
        let last = compositions(book(walks, now: 330))[1]
        XCTAssertEqual(EmakiAccent.due(in: last.month, scene: last.scene).count, 3)
    }

    func testPhotoThatIsGone_leavesNoFlower() {
        let book = book(EmakiWalks.moon(330, count: 1) { walk, _ in walk.photos = ["here", "gone"] }, now: 330)
        let month = book.composition(of: book.leaves[0]) { $0 == "here" ? [[214, 78, 62]] : nil }.month
        XCTAssertEqual(month.walks[0].photos, [[[214, 78, 62]]])
    }

    func testWalkersInTheSouth_getTheirOwnSeason() {
        func day(_ latitude: Double) -> Double {
            compositions(book(EmakiWalks.moon(330, count: 3) { walk, _ in walk.latitude = latitude }, now: 330))[0].month.dayOfYear
        }
        XCTAssertEqual(abs(day(40) - day(-40)), 182, accuracy: 2)
    }

    /// A walker's place is never part of what is painted, cached or compared.
    func testComposition_holdsNoCoordinates() throws {
        let walks = EmakiWalks.moon(330, count: 3) { walk, _ in
            walk.latitude = 40.123456
            walk.longitude = 7.654321
            walk.line = EmakiLine(EmakiWalks.fixes(EmakiWalks.circle(), latitude: 40.123456, longitude: 7.654321))
        }
        let data = try JSONEncoder().encode(compositions(book(walks, now: 330))[0]), text = try XCTUnwrap(String(bytes: data, encoding: .utf8))
        XCTAssertFalse(text.contains("40.12"))
        XCTAssertFalse(text.contains("7.65"))
    }

    func testBusyMoon_paintsFromSixtyWalks() throws {
        let walks = (0..<60).map { index in
            EmakiWalks.walk(EmakiWalks.day(0.1 + Double(index) * 0.45, of: 330)) { $0.line = index % 2 == 0 ? EmakiWalks.loop : EmakiWalks.line }
        }
        XCTAssertNotNil(EmakiPainter.paint(compositions(book(walks, now: 330))[0]))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiBookTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiBookTests
```

Expected: the build fails with "cannot find 'EmakiBook' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiBook.swift`:

```swift
import Foundation

/// Every moon since the first walk, each with its scene decided.
struct EmakiBook: Sendable {
    struct Leaf: Equatable, Sendable {
        let moon: Int
        let scene: EmakiSceneKind
        let visitor: EmakiVisitor?
        /// Where this moon's walks sit in `walks`.
        let range: Range<Int>
        let isFinished: Bool
    }

    /// In order of time.
    let walks: [EmakiWalk]
    /// Oldest first, moons without walks included.
    private(set) var leaves: [Leaf] = []
    /// The one given, with every moon that has ended since.
    private(set) var ledger: EmakiLedger

    private let suns: [Double]
    private let places: [Int?]
    private let wishes: EmakiWishes

    init(_ unordered: [EmakiWalk], ledger: EmakiLedger, wishes: EmakiWishes, now: Date) {
        walks = unordered.filter { $0.start <= now }.sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        suns = EmakiAlmanac.sunHeights(walks)
        places = EmakiPlaces.numbered(walks)
        self.wishes = wishes
        self.ledger = ledger
        guard let first = walks.first else { return }
        var earlier: [EmakiAmounts] = [], scenes: [EmakiSceneKind] = [], from = 0
        for moon in LunationCalendar.lunation(containing: first.start).index...LunationCalendar.lunation(containing: now).index {
            let lunation = LunationCalendar.lunation(at: moon)
            let to = walks[from...].firstIndex { $0.start >= lunation.end } ?? walks.count, range = from..<to
            let amounts = EmakiAmounts(Array(walks[range]), suns: Array(suns[range])), isFinished = now >= lunation.end
            var visitor = EmakiVisitorChoice.visitor(Array(walks[..<to]), suns: Array(suns[..<to]), from: from)?.visitor
            var scene = amounts.scene(after: earlier, last: scenes)
            if let settled = ledger[moon], settled.walks >= range.count {
                scene = settled.scene
                // Archiving may send a visitor away, but never brings another.
                if visitor != settled.visitor { visitor = nil }
            } else if isFinished {
                self.ledger[moon] = .init(scene: scene, visitor: visitor, walks: range.count, brush: EmakiPainter.brush)
            }
            leaves.append(Leaf(moon: moon, scene: scene, visitor: visitor, range: range, isFinished: isFinished))
            if !range.isEmpty {
                earlier.append(amounts)
                scenes.append(scene)
            }
            from = to
        }
    }

    /// The ids behind the owners in a painting of this moon: `.walk(n)` is `kept[n]`, `.released(n)` is `released[n]`.
    func people(of leaf: Leaf) -> (kept: [EmakiWalk], released: [EmakiWalk]) {
        (walks[leaf.range].filter { !$0.isReleased }, walks[leaf.range].filter(\.isReleased))
    }

    /// Everything the painter needs. `colors` gives two colors for a photo, or nil when it is gone.
    func composition(of leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiComposition {
        var seen: [EmakiAccent: Int] = [:]
        for earlier in leaves where earlier.moon < leaf.moon {
            for accent in EmakiAccent.due(in: month(earlier) { _ in nil }, scene: earlier.scene) { seen[accent, default: 0] += 1 }
        }
        let month = month(leaf, colors: colors), due = EmakiAccent.due(in: month, scene: leaf.scene)
        return EmakiComposition(scene: leaf.scene, month: month.without(due.subtracting(EmakiAccent.kept(due, seen: seen))))
    }

    private func month(_ leaf: Leaf, colors: (String) -> [[Double]]?) -> EmakiMonth {
        let lunation = LunationCalendar.lunation(at: leaf.moon), mine = leaf.range.map { (walk: walks[$0], sun: suns[$0], place: places[$0]) }
        let kept = mine.filter { !$0.walk.isReleased }, released = mine.filter(\.walk.isReleased), heights = mine.map(\.sun)
        let here = kept.last { $0.walk.longitude != nil }?.walk ?? walks[..<leaf.range.upperBound].last { $0.longitude != nil }
        let turning = kept.lazy.compactMap { self.turning(on: $0.walk) }.first, lake = returningLake(leaf, kept.map(\.place))
        return EmakiMonth(
            id: leaf.moon,
            dayOfYear: EmakiAlmanac.dayOfYear(lunation, longitude: here?.longitude, isSouthern: isSouthern(kept.map(\.walk))),
            sunElevation: Self.sun(heights, in: leaf.scene),
            temperature: Self.middle(kept.compactMap(\.walk.temperature)) ?? 15,
            humidity: Self.middle(kept.compactMap(\.walk.humidity)).map { $0 <= 1 ? $0 * 100 : $0 } ?? 60,
            visits: lake?.visits ?? 0, returningWalk: lake?.walk,
            rule: rule(kept.map(\.walk), isEmpty: mine.isEmpty, lunation, longitude: here?.longitude),
            visitor: leaf.visitor,
            meteors: kept.contains { EmakiAlmanac.hasMeteors($0.walk, sun: $0.sun) },
            supermoon: EmakiAlmanac.isSupermoon(lunation), winterSolstice: turning == .winterSolstice,
            turningPigment: turning.flatMap(EmakiAlmanac.turningColor).map { let ink = EmakiInk.matching(red: $0[0], green: $0[1], blue: $0[2]); return [ink.x, ink.y, ink.z] },
            element: wishes.zodiac.flatMap { EmakiAlmanac.element(mine.map(\.walk), $0) },
            sign: wishes.zodiac.flatMap { EmakiAlmanac.sign(lunation, $0) }, tree: nil,
            walks: kept.enumerated().map { index, each in
                Self.painted(each.walk, at: index, sun: each.sun, place: each.place, colors: colors)
            },
            released: released.map { .init(km: $0.walk.km, sunElevation: $0.sun) })
    }

    private static func painted(
        _ walk: EmakiWalk, at index: Int, sun: Double, place: Int?, colors: (String) -> [[Double]]?
    ) -> EmakiMonth.Walk {
        let condition: EmakiWeather = switch walk.condition {
        case .overcast, .fog, .haze: .overcast
        case .lightRain, .heavyRain, .thunderstorm: .rain
        case .snow: .snow
        case .wind: .wind
        case .clear, .partlyCloudy, nil: .clear
        }
        return EmakiMonth.Walk(
            index: index, km: walk.km, climb: walk.climb, sitMinutes: walk.sitMinutes, talkMinutes: walk.talkMinutes,
            photos: walk.photos.compactMap(colors), condition: condition, windSpeed: walk.windSpeed ?? 0, sunElevation: sun,
            dwell: walk.line?.dwell ?? [], route: walk.line?.route ?? [], profile: walk.line?.profile, mark: walk.mark,
            seekArrivals: walk.seekArrivals, honorArrival: walk.honorArrival, waypoints: walk.waypoints, place: place)
    }

    /// The place walked most by the end of this moon, among those walked in it, and the newest walk there.
    private func returningLake(_ leaf: Leaf, _ kept: [Int?]) -> (walk: Int, visits: Int)? {
        let visits = Dictionary(grouping: places[..<leaf.range.upperBound].compactMap(\.self), by: \.self).mapValues(\.count)
        let mine = kept.enumerated().compactMap { index, place in place.map { (walk: index, visits: visits[$0] ?? 0) } }
        return mine.max { ($0.visits, $0.walk) < ($1.visits, $1.walk) }
    }

    private func rule(_ kept: [EmakiWalk], isEmpty: Bool, _ lunation: Lunation, longitude: Double?) -> EmakiRule? {
        if isEmpty { return .noWalks }
        if kept.contains(where: EmakiAlmanac.isEclipsed) { return .eclipse }
        return EmakiAlmanac.isBlueMoon(lunation, longitude: longitude) ? .blueMoon : nil
    }

    private func turning(on walk: EmakiWalk) -> SeasonalMarker? {
        TurningDayService.turning(for: walk.start, hemisphere: isSouthern([walk]) ? .southern : .northern)
    }

    /// Where most of these walks were.
    private func isSouthern(_ walks: [EmakiWalk]) -> Bool {
        let latitudes = walks.compactMap(\.latitude), south = latitudes.count { $0 < 0 }
        return latitudes.isEmpty ? wishes.hemisphere == .southern : south * 2 > latitudes.count
    }

    /// The middle height of the month's sun. A night of lanterns is always dark.
    private static func sun(_ heights: [Double], in scene: EmakiSceneKind) -> Double {
        let night = scene == .lanterns ? middle(heights.filter { $0 < EmakiAlmanac.night }) : nil
        return night ?? middle(heights) ?? -14
    }

    private static func middle(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.sorted()[values.count / 2] }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiBook.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiBookTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): decide every moon since the first walk"
```

### Task 10: Reading walks from the database

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiReader.swift`
- Test: `UnitTests/Emaki/EmakiReaderTests.swift`

**Interfaces:**
- Consumes: `EmakiWalk`, `EmakiLine`, CoreStore
- Produces: `EmakiReader.walks(in: DataStack, archived: Set<String>) async throws -> [EmakiWalk]`. `archived` is `Set(UserPreferences.archivedWalkRegistry.value.keys)`

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiReaderTests.swift`:

```swift
import CoreStore
import XCTest
@testable import Pilgrim

final class EmakiReaderTests: XCTestCase {
    private var stack: DataStack!

    override func setUpWithError() throws {
        stack = DataStack(PilgrimV7.schema)
        try stack.addStorageAndWait(InMemoryStore())
    }

    override func tearDown() { stack = nil }

    @discardableResult
    private func save(at start: Date = EmakiWalks.day(3, of: 330), fixes: [EmakiFix] = [], _ change: @escaping (Walk) -> Void = { _ in }) throws -> UUID {
        let id = UUID()
        try stack.perform(synchronous: { transaction in
            let walk = transaction.create(Into<Walk>())
            walk._uuid .= id
            walk._startDate .= start
            walk._endDate .= start.addingTimeInterval(3600)
            walk._distance .= 4200
            walk._meditateDuration .= 600
            walk._talkDuration .= 900
            walk._ascend .= 80
            change(walk)
            for fix in fixes {
                let sample = transaction.create(Into<RouteDataSample>())
                sample._uuid .= UUID()
                sample._latitude .= fix.latitude
                sample._longitude .= fix.longitude
                sample._altitude .= fix.altitude
                sample._timestamp .= fix.time
                sample._workout .= walk
            }
        })
        return id
    }

    func testWalk_comesOutWithItsNumbersAndRoute() async throws {
        let fixes = EmakiWalks.fixes(EmakiWalks.circle())
        try save(fixes: fixes.reversed()) { walk in
            walk._weatherCondition .= "snow"
            walk._weatherTemperature .= -3
            walk._favicon .= "leaf"
        }
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        XCTAssertEqual([walk.km, walk.sitMinutes, walk.talkMinutes, walk.climb], [4.2, 10, 15, 80])
        XCTAssertEqual(walk.condition, .snow)
        XCTAssertEqual(walk.temperature, -3)
        XCTAssertEqual(walk.mark, .peaceful)
        XCTAssertEqual(walk.latitude, fixes[0].latitude, "in order of time, whatever the order in the database")
        XCTAssertEqual(walk.line, EmakiLine(fixes))
    }

    func testOnlyItsOwnRoute() async throws {
        try save(at: EmakiWalks.day(1, of: 330), fixes: EmakiWalks.fixes(EmakiWalks.circle()))
        try save(at: EmakiWalks.day(2, of: 330), fixes: EmakiWalks.fixes(EmakiWalks.straight()))
        let walks = try await EmakiReader.walks(in: stack, archived: [])
        XCTAssertEqual(walks.map(\.isLoop), [true, false])
    }

    func testEvents_becomeArrivals() async throws {
        let stack = try XCTUnwrap(stack)
        let id = try save()
        try stack.perform(synchronous: { transaction in
            let walk = try XCTUnwrap(transaction.fetchOne(From<Walk>().where(\._uuid == id)))
            for type in [WalkEvent.EventType.seekArrival, .seekArrival, .honorMode, .honorArrival] {
                let event = transaction.create(Into<WalkEvent>())
                event._uuid .= UUID()
                event._eventType .= type
                event._workout .= walk
            }
        })
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: []).first)
        XCTAssertEqual(walk.seekArrivals, 2)
        XCTAssertTrue(walk.isHonor)
        XCTAssertTrue(walk.honorArrival)
    }

    /// Whatever the database might still hold for an archived walk, the Emaki never sees it.
    func testArchivedWalk_comesOutWithFiveNumbersOnly() async throws {
        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.circle())) { $0._favicon .= "star" }
        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [id.uuidString]).first)
        XCTAssertTrue(walk.isReleased)
        XCTAssertEqual([walk.km, walk.sitMinutes, walk.talkMinutes], [4.2, 10, 15])
        XCTAssertNil(walk.line)
        XCTAssertNil(walk.latitude)
        XCTAssertNil(walk.mark)
        XCTAssertEqual(walk.climb, 0)
    }

    func testCancelledReading_stops() async throws {
        try save(fixes: EmakiWalks.fixes(EmakiWalks.circle()))
        let stack = try XCTUnwrap(stack)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await EmakiReader.walks(in: stack, archived: [])
        }
        do {
            _ = try await task.value
            XCTFail("kept reading")
        } catch is CancellationError {}
    }

    private func XCTUnwrapAsync<T>(_ value: @autoclosure () async throws -> T?) async throws -> T {
        let value = try await value()
        return try XCTUnwrap(value)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiReaderTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiReaderTests
```

Expected: the build fails with "cannot find 'EmakiReader' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiReader.swift`:

```swift
import CoreStore
import Foundation

/// Brings walks out of the database as plain values.
enum EmakiReader {
    /// Reads one route at a time and lets go of the database in between, so that saving a walk never waits for all of them.
    static func walks(in stack: DataStack, archived: Set<String>) async throws -> [EmakiWalk] {
        var walks = try await read(stack) { transaction in
            try transaction.fetchAll(From<Walk>().orderBy(.ascending(\._startDate))).compactMap { summary(of: $0, archived: archived) }
        }
        for index in walks.indices where !walks[index].isReleased {
            try Task.checkCancellation()
            let id = walks[index].id, fixes = try await read(stack) { try route(of: id, in: $0) }
            walks[index].latitude = fixes.first?.latitude
            walks[index].longitude = fixes.first?.longitude
            walks[index].line = EmakiLine(fixes)
        }
        return walks
    }

    private static func read<Result>(
        _ stack: DataStack, _ body: @escaping (AsynchronousDataTransaction) throws -> Result
    ) async throws -> Result {
        try await withCheckedThrowingContinuation { continuation in
            stack.perform(asynchronous: body) { result in
                switch result {
                case .success(let value): continuation.resume(returning: value)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func summary(of walk: Walk, archived: Set<String>) -> EmakiWalk? {
        guard let id = walk._uuid.value else { return nil }
        var result = EmakiWalk(id: id, start: walk._startDate.value, end: walk._endDate.value)
        result.isReleased = archived.contains(id.uuidString)
        result.km = walk._distance.value / 1000
        result.sitMinutes = walk._meditateDuration.value / 60
        result.talkMinutes = walk._talkDuration.value / 60
        if result.isReleased { return result }
        result.climb = walk._ascend.value
        result.condition = walk._weatherCondition.value.flatMap(WeatherCondition.init)
        result.temperature = walk._weatherTemperature.value
        result.humidity = walk._weatherHumidity.value
        result.windSpeed = walk._weatherWindSpeed.value
        result.mark = walk._favicon.value.flatMap(WalkFavicon.init).map { favicon in
            switch favicon {
            case .flame: .transformative
            case .leaf: .peaceful
            case .star: .extraordinary
            }
        }
        let events = walk._workoutEvents.value.map { $0._eventType.value }
        result.seekArrivals = events.count { $0 == .seekArrival }
        result.isHonor = events.contains(.honorMode)
        result.honorArrival = events.contains(.honorArrival)
        result.waypoints = walk._waypoints.value.count
        result.photos = walk._walkPhotos.value.sorted { $0._capturedAt.value < $1._capturedAt.value }.map { $0._localIdentifier.value }
        return result
    }

    /// Four columns as plain rows. Loading every sample as an object takes many times longer.
    private static func route(of id: UUID, in transaction: AsynchronousDataTransaction) throws -> [EmakiFix] {
        guard let walk = try transaction.fetchOne(From<Walk>().where(\._uuid == id)) else { return [] }
        return try transaction.queryAttributes(
            From<RouteDataSample>()
                .select(
                    NSDictionary.self, .attribute(\._timestamp), .attribute(\._latitude), .attribute(\._longitude), .attribute(\._altitude))
                .where(\._workout == walk)
                .orderBy(.ascending(\._timestamp))
        ).compactMap { row in
            guard let time = row["timestamp"] as? Date, let latitude = row["latitude"] as? Double,
                  let longitude = row["longitude"] as? Double, let altitude = row["altitude"] as? Double else { return nil }
            return EmakiFix(latitude: latitude, longitude: longitude, altitude: altitude, time: time)
        }
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiReader.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiReaderTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): read walks without holding up the database"
```

### Task 11: Colors from photos

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiPhotoColors.swift`
- Create: `Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift`
- Test: `UnitTests/Emaki/EmakiPhotoColorsTests.swift`

**Interfaces:**
- Consumes: Core Graphics, Photos
- Produces: `EmakiPhotoColors.colors(of: CGImage) -> [[Double]]?`, `EmakiPhotoLibrary.colors(of identifier: String) -> [[Double]]?`, which fits the `colors` argument of `EmakiBook.composition`

`EmakiPhotoLibrary` has no unit test, because a test cannot put photos in the library without a permission dialog. It only fetches, and is checked on a phone in plan 3. It follows `JourneyViewerView.loadPhotoDataUrl`.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiPhotoColorsTests.swift`:

```swift
import CoreGraphics
import XCTest
@testable import Pilgrim

final class EmakiPhotoColorsTests: XCTestCase {
    /// Bands of color from top to bottom, each with its share of the height.
    private func photo(_ bands: [(share: CGFloat, red: CGFloat, green: CGFloat, blue: CGFloat)]) throws -> CGImage {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let sheet = try XCTUnwrap(CGContext(
            data: nil, width: 280, height: 280, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        var y: CGFloat = 0
        for band in bands {
            sheet.setFillColor(CGColor(srgbRed: band.red, green: band.green, blue: band.blue, alpha: 1))
            sheet.fill(CGRect(x: 0, y: y, width: 280, height: band.share * 280))
            y += band.share * 280
        }
        return try XCTUnwrap(sheet.makeImage())
    }

    func testSmallRedFlowerInALargeMeadow_comesFirst() throws {
        let colors = try XCTUnwrap(EmakiPhotoColors.colors(of: photo([(0.8, 0.3, 0.6, 0.25), (0.2, 0.85, 0.2, 0.2)])))
        XCTAssertEqual(colors.count, 2)
        XCTAssertGreaterThan(colors[0][0], 200)
        XCTAssertLessThan(colors[0][1], 80)
    }

    func testGrayPhoto_hasNoColors() throws {
        XCTAssertNil(EmakiPhotoColors.colors(of: try photo([(1, 0.5, 0.5, 0.5)])))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPhotoColorsTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiPhotoColorsTests
```

Expected: the build fails with "cannot find 'EmakiPhotoColors' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiPhotoColors.swift`:

```swift
import CoreGraphics
import Foundation

/// Finds the two colors a photo would leave as a flower.
enum EmakiPhotoColors {
    private struct Pile { var weight = 0.0, sum = SIMD3<Double>.zero }

    /// Nil when nothing in the photo has a color of its own.
    static func colors(of photo: CGImage) -> [[Double]]? {
        let side = 28
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let sheet = CGContext(
            data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        sheet.interpolationQuality = .medium
        sheet.draw(photo, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = sheet.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var piles = [Pile](repeating: Pile(), count: 18)
        for pixel in 0..<side * side {
            let color = SIMD3(Double(data[pixel * 4]), Double(data[pixel * 4 + 1]), Double(data[pixel * 4 + 2]))
            let most = color.max(), range = most - color.min()
            if most < 60 || range < 38 { continue }
            let hue = hue(of: color, most: most, range: range), depth = range / most
            // Leaves and sky fill most photos. Held back, they leave room for what the walker stopped for.
            let interest = (1..<2.9).contains(hue) ? 0.12 : ((3..<4.25).contains(hue) ? 0.3 : 1)
            let weight = depth * depth * pow(most / 255, 1.5) * interest, pile = min(17, Int(hue * 3))
            piles[pile].weight += weight
            piles[pile].sum += color * weight
        }
        let found = piles.filter { $0.weight > 0 }.sorted { $0.weight > $1.weight }.prefix(2).map { $0.sum / $0.weight }
        return found.isEmpty ? nil : found.map { [$0.x.rounded(), $0.y.rounded(), $0.z.rounded()] }
    }

    /// 0 to 6: red, yellow, green, cyan, blue, magenta and back.
    private static func hue(of color: SIMD3<Double>, most: Double, range: Double) -> Double {
        if most == color.x {
            let hue = (color.y - color.z) / range
            return hue < 0 ? hue + 6 : hue
        }
        return most == color.y ? (color.z - color.x) / range + 2 : (color.x - color.y) / range + 4
    }
}
```

`Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift`:

```swift
import Photos
import UIKit

/// Reads flower colors from photos kept with a walk. Call it off the main thread.
enum EmakiPhotoLibrary {
    /// Nil when the photo is gone, lives only in iCloud, or has no color. Never asks for permission and never downloads.
    static func colors(of identifier: String) -> [[Double]]? {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = false
        options.isSynchronous = true
        options.resizeMode = .fast
        var found: [[Double]]?
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 112, height: 112), contentMode: .aspectFill, options: options
        ) { image, _ in found = image?.cgImage.flatMap(EmakiPhotoColors.colors) }
        return found
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPhotoColors.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiPhotoColorsTests
```

Expected: PASS, 0 failures.

- [ ] **Step 5: Lint and commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki UnitTests/Emaki
git add Pilgrim/Models UnitTests/Emaki Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): take flower colors from kept photos"
```

### Task 12: Prove it whole

**Files:**
- Modify: this file, at "Results"

- [ ] **Step 1: Run the full unit suite**

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -skip-testing:ScreenshotTests -skip-testing:UnitTests/NLAssetWarmupTests
```

Expected: 0 failures.

- [ ] **Step 2: Paint the owner's moons again.** Build the finished sources on the owner's Mac against their export, outside the repository, and compare with the ten pictures they approved with this plan. Expected: the same scenes. Nothing from the export is committed, published or copied into the repository.

- [ ] **Step 3: On the phone, when one is connected,** time `EmakiReader.walks` and `EmakiBook` together with plan 1's open speed test. Expected: under 5 seconds for 200 walks on an iPhone SE (3rd generation), off the main thread. If it is slower, plan 3 keeps `EmakiLine` values between launches, purged with their walk.

- [ ] **Step 4: Write the results below and commit**

```bash
git add docs/superpowers/plans/2026-12-22-emaki-2-month.md
git commit -m "docs(emaki): record how the month performs"
```

## What this plan leaves alone

No screen shows a painting yet, and nothing in the app makes a book. Until plan 3 the app behaves as before, except that deleting everything also deletes the ledger file, if there is one.

Plan 3 has to:

- make a book when the Emaki is first shown and after each walk, and write its ledger back
- never read or paint during a walk, and stop a painting when a walk begins
- purge cached images when a walk is archived, deleted or replaced
- light the whole painting for a walk that owns nothing in High range

## Results

Built 2026-12-22. The code blocks above are what was planned. The branch differs where building and a fresh review found problems:

| Found | Now |
|---|---|
| Archived walks borrowed the sun from later moons | Only from their own moon or earlier, else from the first walk after |
| Archiving could change a finished moon's sky, season, tree, animal or accents | The ledger keeps everything that was decided, not only the scene |
| Archiving the walk on an eclipse or solstice took that away | The date of an archived walk still counts |
| Absurd numbers in an imported file crashed the painter | The reader leaves them out |
| Photo colors relied on memory that Swift may free | Core Graphics owns it |

| Check | Result |
|---|---|
| Full unit suite | 2,083 tests, 0 failures, 43 skipped |
| Real export, on the owner's Mac | Same ten scenes and visitors. Newly painted: one lunar eclipse, equinox and solstice colors, two nights of falling stars, all from archived walks |
| That export archived at random, 200 times | No finished moon lost anything but shapes and the marks of archived walks |
| Deciding all ten moons of 280 walks, on a Mac | 2.5 ms |
| 2,000 made-up walks in one city, 1,001 places, on a Mac | 3.8 s with a test run going on beside it |
| Phone | Not measured. No phone was connected |

Plan 3 also has to:

- make the cache key from the whole composition, because visits, animals and accents depend on earlier moons too
- read again when a walk is archived while reading
- not make the book from nothing after each walk if a phone needs long for it
