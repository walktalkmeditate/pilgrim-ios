# Emaki 3 of 3: the scroll

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the paintings: a card after each walk, a scroll of every moon beside the seals, touching a painting to find a walk, and one still image to share.

**Architecture:** `EmakiStudio`, an actor with its own utility queue, reads the walks, makes the `EmakiBook` of plan 2 and paints one moon at a time, resting while a walk is on. `EmakiShelf` keeps the pictures and the ledger on disk and forgets them in the same step that removes a walk. The screens hold an `EmakiUnrolling`, which keeps at most three paintings in memory.

**Tech Stack:** Swift 5, SwiftUI, Observation, ImageIO (HEIC), CryptoKit, XCTest. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-21-emaki-design.md`, sections 7 and 8

## The three plans

| Plan | Delivers | State |
|---|---|---|
| 1. The brush | A month of values in, a painting out | Built. Phone timing open |
| 2. The month | Real walks to values, backfill included | Built |
| **3. The scroll** (this one) | Everything a walker sees, and forgetting | Built. Phone timing open |

## Already proven

The code below was built in the app, run, looked at, and taken out again. It was then copied back out of this document one task at a time:

| Check | Result |
|---|---|
| Tasks 1 to 9 followed in order from this document | Each fails as its step 2 says, then passes |
| The whole unit suite with everything in place, in the iOS simulator | 2,123 tests: 2,079 passed, 43 skipped, 1 failed. The failure was a test here that compared two stopwatch times. It now counts passes over the page instead, and passes; the suite was not run again after that one test changed |
| The 85 reference pictures, part of that run | Unchanged |
| Four safeguards removed on purpose: the edition check when writing, reading again, resting, and giving up a spoiled page | Eight tests fail |
| The whole path by touch: seals, scroll, painting, walk, card, scroll | Works on iPhone 17 Pro and iPhone SE (3rd generation) simulators |
| One picture on disk | 0.2 to 0.35 MB |

Not yet known: speed and memory on a phone. Task 10 measures them.

## Decisions for the owner

These are choices the spec left open. Each is a small change if it should be different.

1. **The seal** on a shared image is a red square with 歩, "to walk".
2. **A walk that owns nothing in its painting,** which happens in High range, lights the whole painting. The spec said nothing about it.
3. **"Full screen" is a page inside the sheet,** reached with a zoom. Opening a walk then closes one sheet instead of two.
4. **A list button** beside the share button offers the same walks as touching does. It is there for VoiceOver, and visible to everyone.
5. **Newest on the left,** like the seals, and older moons to the right.
6. **Very short walks** still leave no mark of their own. The "small reed bank" in the spec's table is not drawn.

## Global Constraints

- No database migration, no network, no new dependencies, iOS 18 and later.
- One painting at a time, off the main thread, at utility priority. Never during an active walk or meditation. Work in progress stops when a walk begins.
- Archiving, deleting or replacing a walk removes that moon's cached images in the same step that removes the walk's other files, only after the database change succeeds. `deleteAll` clears every image and the ledger.
- Released means released: an archived walk shows its date and opens nothing.
- The app never asks for photo access because of the Emaki, and never downloads a photo.
- No timers and no repeating animation. The reveal runs once. Reduce Motion fades.
- No badge, no notification, no statistics on a shared image.
- `Constants.Typography.*` in SwiftUI, never `.system()`.
- Tests use made-up walks only. No real walk enters this repository.
- American English. Comments explain why. SwiftLint passes with no new warnings.
- Every new Swift file is registered with `ruby scripts/xcode-add.rb`, and `project.pbxproj` is committed with it.
- TestFlight builds only on the owner's explicit word.

The tasks run tests with this shell function. Define it once in each new shell:

```bash
t() { xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' "$@"; }
```

## Review Focus

1. **A walk archived while its moon is being read or painted.** The picture still holds its route, and must reach neither the disk nor the ledger. Pinned in tasks 3 and 5.
2. **A walk that begins, or begins and is called off, in the middle of a painting.** The painting stops, and a half-finished one is never kept or shown. Pinned in tasks 1 and 5.
3. **A mark or photo added on the summary while its card is on screen.** The moon is painted again, once, and the old picture leaves the disk. Pinned in task 5.
4. **Years of moons scrolled through in one go.** No more than three paintings stay in memory. Pinned in task 8.
5. **Pictures that iOS removed or that are damaged.** They are painted again without a word. Pinned in task 3.

### Task 1: A painting that can be stopped

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiWork.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiCanvas.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPainter.swift`
- Test: `UnitTests/Emaki/EmakiWorkTests.swift`

**Interfaces:**
- Consumes: `EmakiPainter.painting(_:)`, `EmakiCanvas.rows`
- Produces: `EmakiWork.isWanted: @Sendable () -> Bool`, a task-local that is false in a cancelled task unless set otherwise; `EmakiWork.check() throws` (throws `CancellationError`)

The painter knows nothing of screens or walks. It asks one question before each pass over the page, and once the answer has been no, the page is spoiled for good, even if the answer changes back.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiWorkTests.swift`:

```swift
import CoreStore
import XCTest
@testable import Pilgrim

final class EmakiWorkTests: XCTestCase {
    private final class Switch: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var asked = 0
        let offFrom, onAgainFrom: Int
        init(offFrom: Int, onAgainFrom: Int = .max) { (self.offFrom, self.onAgainFrom) = (offFrom, onAgainFrom) }
        func isWanted() -> Bool {
            lock.withLock {
                asked += 1
                return asked < offFrom || asked >= onAgainFrom
            }
        }
    }

    private func paint(_ wanted: Switch) throws -> EmakiPainting? {
        let composition = try EmakiFixtures.composition("range")
        return EmakiWork.$isWanted.withValue({ wanted.isWanted() }) { EmakiPainter.painting(composition) }
    }

    func testUnwantedPainting_isNil() throws {
        XCTAssertNil(try paint(Switch(offFrom: 1)))
        XCTAssertNotNil(try paint(Switch(offFrom: .max)))
    }

    /// A walk that begins and is called off again must not leave a picture with a hole in it.
    func testPaintingInterruptedForAMoment_isNeverShownUnfinished() throws {
        XCTAssertNil(try paint(Switch(offFrom: 5, onAgainFrom: 6)))
    }

    /// Every pass over the page asks first, so passes that no longer ask are passes that no longer happen.
    func testInterruptedPainting_skipsEverythingAfter() throws {
        let whole = Switch(offFrom: .max), cut = Switch(offFrom: 5)
        _ = try paint(whole)
        _ = try paint(cut)
        XCTAssertGreaterThan(whole.asked, 20)
        XCTAssertEqual(cut.asked, 5)
    }

    func testCancelledTask_stopsPainting() async throws {
        let composition = try EmakiFixtures.composition("range")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return EmakiPainter.painting(composition) == nil
        }
        let isNil = await task.value
        XCTAssertTrue(isNil)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiWorkTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiWorkTests -only-testing:UnitTests/EmakiEdgeTests
```

Expected: the build fails with "cannot find 'EmakiWork' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiWork.swift`:

```swift
import Foundation

/// Whether what is being read or painted is still wanted. A closed screen or a walk that begins makes it unwanted.
enum EmakiWork {
    @TaskLocal static var isWanted: @Sendable () -> Bool = { !Task.isCancelled }

    static func check() throws {
        if !isWanted() { throw CancellationError() }
    }
}
```

`Pilgrim/Models/Emaki/EmakiCanvas.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiCanvas.swift b/Pilgrim/Models/Emaki/EmakiCanvas.swift
--- a/Pilgrim/Models/Emaki/EmakiCanvas.swift
+++ b/Pilgrim/Models/Emaki/EmakiCanvas.swift
@@ -25,6 +25,8 @@ final class EmakiCanvas {
     let brush: CGContext
     private let mask: UnsafeMutablePointer<UInt8>
     private let noise = EmakiNoise.shared
+    /// Some of the painting was skipped, so none of it may be shown.
+    private var isAbandoned = false
 
     init?(paper: EmakiPigment) {
         let count = Self.width * Self.height
@@ -77,7 +79,11 @@ final class EmakiCanvas {
     /// Runs `row` for every y in the range, several rows at once. A row may
     /// touch only its own pixels and must not draw from an EmakiRandom.
     func rows(_ range: Range<Int>, _ row: (Int) -> Void) {
-        guard !range.isEmpty else { return }
+        guard !range.isEmpty, !isAbandoned else { return }
+        guard EmakiWork.isWanted() else {
+            isAbandoned = true
+            return
+        }
         let bands = min(12, range.count)
         DispatchQueue.concurrentPerform(iterations: bands) { band in
             let from = range.lowerBound + range.count * band / bands
@@ -169,7 +175,7 @@ final class EmakiCanvas {
                 }
             }
         }
-        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
+        guard !isAbandoned, let provider = CGDataProvider(data: Data(bytes) as CFData),
               let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
         return CGImage(
             width: Self.width, height: Self.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
```

`Pilgrim/Models/Emaki/EmakiPainter.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiPainter.swift b/Pilgrim/Models/Emaki/EmakiPainter.swift
--- a/Pilgrim/Models/Emaki/EmakiPainter.swift
+++ b/Pilgrim/Models/Emaki/EmakiPainter.swift
@@ -18,7 +18,7 @@ enum EmakiPainter {
 
     static func paint(_ composition: EmakiComposition) -> CGImage? { painting(composition)?.image }
 
-    /// Nil when a value in the composition cannot be painted.
+    /// Nil when a value in the composition cannot be painted, or when the painting stops being wanted.
     static func painting(_ composition: EmakiComposition) -> EmakiPainting? {
         guard let month = composition.month.prepared() else { return nil }
         return oneAtATime.withLock { painting(of: month, as: composition.scene) }
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiWork.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiWorkTests -only-testing:UnitTests/EmakiEdgeTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiCanvas.swift Pilgrim/Models/Emaki/EmakiPainter.swift Pilgrim/Models/Emaki/EmakiWork.swift UnitTests/Emaki/EmakiWorkTests.swift
git add Pilgrim/Models/Emaki/EmakiCanvas.swift Pilgrim/Models/Emaki/EmakiPainter.swift Pilgrim/Models/Emaki/EmakiWork.swift UnitTests/Emaki/EmakiWorkTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): stop a painting that is no longer wanted"
```

### Task 2: Finding a walk in a painting

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiPart.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiOwnerMap.swift`
- Test: `UnitTests/Emaki/EmakiSample.swift`
- Test: `UnitTests/Emaki/EmakiPartTests.swift`

**Interfaces:**
- Consumes: `EmakiOwnerMap`, `EmakiOwner`
- Produces: `EmakiOwnerMap.owner(near: Double, _: Double) -> EmakiOwner?` in fractions of the page, `.owner(column:row:)`, `.data`, `init?(_ data: Data)`, `.byteCount`; `EmakiPart.mask(of: EmakiOwner, in: EmakiOwnerMap) -> CGImage?`; test helper `EmakiSample.painting()`

A fingertip is wider than a stream, so touching looks a little around the point. The same map becomes a soft mask that lights one walk. A walk that owns nothing has no mask, and then the whole painting stays lit.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiSample.swift`:

```swift
import CoreGraphics
import Foundation
@testable import Pilgrim

enum EmakiSample {
    /// A page of one color, with walk 0 in its top left tenth and the first released walk below that.
    static func painting() -> EmakiPainting {
        let context = CGContext(
            data: nil, width: 100, height: 150, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 150))
        var owners = EmakiOwnerMap()
        for row in 0..<15 {
            for column in 0..<10 {
                owners.claim(column: column, row: row, for: .walk(0))
                owners.claim(column: column, row: row + 15, for: .released(0))
            }
        }
        return EmakiPainting(image: context.makeImage()!, owners: owners)
    }
}
```

`UnitTests/Emaki/EmakiPartTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiPartTests: XCTestCase {
    private let owners = EmakiSample.painting().owners

    func testMask_coversTheWalkAndLittleElse() throws {
        let mask = try XCTUnwrap(EmakiPart.mask(of: .walk(0), in: owners)), bytes = try XCTUnwrap(mask.dataProvider?.data as Data?)
        func alpha(_ column: Int, _ row: Int) -> UInt8 { bytes[(row * 100 + column) * 4 + 3] }
        XCTAssertEqual([mask.width, mask.height], [100, 150])
        XCTAssertGreaterThan(alpha(4, 7), 250)
        XCTAssertEqual(alpha(20, 7), 0)
        XCTAssertTrue((1..<250).contains(alpha(11, 7)), "a soft edge")
    }

    func testWalkThatOwnsNothing_hasNoMask() { XCTAssertNil(EmakiPart.mask(of: .walk(1), in: owners)) }

    func testFingertip_findsTheNearestWalk() {
        XCTAssertEqual(owners.owner(near: 0.05, 0.05), .walk(0))
        XCTAssertEqual(owners.owner(near: 0.125, 0.05), .walk(0), "just beside it")
        XCTAssertEqual(owners.owner(near: 0.05, 0.11), .released(0))
        XCTAssertNil(owners.owner(near: 0.5, 0.5))
        XCTAssertEqual(owners.owner(near: -0.01, 0.05), .walk(0), "off the edge of the page")
        XCTAssertNil(owners.owner(near: 5, 5))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiSample.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPartTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiPartTests -only-testing:UnitTests/EmakiOwnerMapTests
```

Expected: the build fails with "cannot find 'EmakiPart' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiPart.swift`:

```swift
import CoreGraphics
import Foundation

/// Where one walk is in a painting, as a soft mask a hundredth the size of the page.
enum EmakiPart {
    /// Opaque over what `owner` painted, clear elsewhere. Nil when it painted nothing that can be told apart.
    static func mask(of owner: EmakiOwner, in owners: EmakiOwnerMap) -> CGImage? {
        let columns = EmakiOwnerMap.columns, rows = EmakiOwnerMap.rows
        var cells = [Double](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns where owners.owner(column: column, row: row) == owner { cells[row * columns + column] = 1 }
        }
        guard cells.contains(1) else { return nil }
        // Spread first, so that blurring the edge does not eat into thin water.
        cells = spread(cells, columns, rows) { max($0, $1) }
        for _ in 0..<2 { cells = spread(cells, columns, rows) { $0 + $1 / 9 } }
        let bytes = Data(cells.flatMap { value -> [UInt8] in
            let alpha = UInt8((EmakiMath.clamp(value) * 255).rounded())
            return [alpha, alpha, alpha, alpha]
        })
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func spread(_ cells: [Double], _ columns: Int, _ rows: Int, _ add: (Double, Double) -> Double) -> [Double] {
        (0..<rows * columns).map { index in
            let row = index / columns, column = index % columns
            var value = 0.0
            for y in max(0, row - 1)...min(rows - 1, row + 1) {
                for x in max(0, column - 1)...min(columns - 1, column + 1) { value = add(value, cells[y * columns + x]) }
            }
            return value
        }
    }
}
```

`Pilgrim/Models/Emaki/EmakiOwnerMap.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiOwnerMap.swift b/Pilgrim/Models/Emaki/EmakiOwnerMap.swift
--- a/Pilgrim/Models/Emaki/EmakiOwnerMap.swift
+++ b/Pilgrim/Models/Emaki/EmakiOwnerMap.swift
@@ -12,6 +12,17 @@ struct EmakiOwnerMap {
     /// 0 is nobody, positive a walk, negative a released walk; both count from one.
     private var cells = [Int16](repeating: 0, count: columns * rows)
 
+    static let byteCount = columns * rows * MemoryLayout<Int16>.size
+
+    init() {}
+
+    init?(_ data: Data) {
+        guard data.count == Self.byteCount else { return nil }
+        _ = cells.withUnsafeMutableBytes { data.copyBytes(to: $0) }
+    }
+
+    var data: Data { cells.withUnsafeBytes { Data($0) } }
+
     mutating func claim(column: Int, row: Int, for owner: EmakiOwner) {
         guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return }
         cells[row * Self.columns + column] = switch owner {
@@ -22,10 +33,24 @@ struct EmakiOwnerMap {
 
     func owner(x: Double, y: Double) -> EmakiOwner? {
         guard x >= 0, x < 1, y >= 0, y < 1 else { return nil }
-        let value = Int(cells[Int(y * Double(Self.rows)) * Self.columns + Int(x * Double(Self.columns))])
+        return owner(column: Int(x * Double(Self.columns)), row: Int(y * Double(Self.rows)))
+    }
+
+    func owner(column: Int, row: Int) -> EmakiOwner? {
+        guard (0..<Self.columns).contains(column), (0..<Self.rows).contains(row) else { return nil }
+        let value = Int(cells[row * Self.columns + column])
         if value == 0 { return nil }
         return value > 0 ? .walk(value - 1) : .released(-value - 1)
     }
+
+    /// The nearest owner a fingertip there would cover.
+    func owner(near x: Double, _ y: Double) -> EmakiOwner? {
+        let column = Int((x * Double(Self.columns)).rounded(.down)), row = Int((y * Double(Self.rows)).rounded(.down)), reach = 4
+        let around = (-reach...reach).flatMap { down in (-reach...reach).map { (across: $0, down: down) } }
+        return around.filter { $0.across * $0.across + $0.down * $0.down <= reach * reach }
+            .sorted { $0.across * $0.across + $0.down * $0.down < $1.across * $1.across + $1.down * $1.down }
+            .lazy.compactMap { owner(column: column + $0.across, row: row + $0.down) }.first
+    }
 }
 
 extension EmakiCanvas {
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPart.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiPartTests -only-testing:UnitTests/EmakiOwnerMapTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiOwnerMap.swift Pilgrim/Models/Emaki/EmakiPart.swift UnitTests/Emaki/EmakiPartTests.swift UnitTests/Emaki/EmakiSample.swift
git add Pilgrim/Models/Emaki/EmakiOwnerMap.swift Pilgrim/Models/Emaki/EmakiPart.swift UnitTests/Emaki/EmakiPartTests.swift UnitTests/Emaki/EmakiSample.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): find and light one walk in a painting"
```

### Task 3: A shelf that forgets

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiShelf.swift`
- Test: `UnitTests/Emaki/EmakiSampleShelf.swift`
- Test: `UnitTests/Emaki/EmakiShelfTests.swift`

**Interfaces:**
- Consumes: `EmakiLedgerFile`, `EmakiPainting`, `EmakiOwnerMap.data`, `LunationCalendar`
- Produces: `EmakiShelf.standard`, `init(folder:ledgerFile:)`, `.edition: Int`, `static key(_:brush:) -> String?`, `painting(of:key:)`, `keep(_ painting:of:key:edition:)`, `colors()`, `keep(_ colors:edition:)`, `ledger()`, `keep(_ ledger:edition:)`, `share(_ png:named:edition:) -> URL?`, `forget(walksFrom: [Date])`, `forgetEverything()`; test helper `EmakiSampleShelf` with `shelf`, `pictures`, `clean()`

A picture holds the shapes of routes, so it has to go when they go, including one that is still being painted at that moment. Every forgetting starts a new edition, and nothing begun in an older edition is kept. Pictures lie in the Caches folder, so iOS may take them when space is short; they are painted again.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiSampleShelf.swift`:

```swift
import Foundation
@testable import Pilgrim

/// A shelf in a folder of its own.
final class EmakiSampleShelf: Sendable {
    let shelf: EmakiShelf
    private let folder = URL.temporaryDirectory.appending(path: "emaki-\(UUID().uuidString)")

    init() {
        shelf = EmakiShelf(folder: folder.appending(path: "pictures"), ledgerFile: EmakiLedgerFile(url: folder.appending(path: "ledger.json")))
    }

    func clean() { try? FileManager.default.removeItem(at: folder) }

    /// File names, each beginning with its moon.
    var pictures: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: shelf.folder.path)) ?? []).filter { $0.contains("_") }.sorted() }
}
```

`UnitTests/Emaki/EmakiShelfTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiShelfTests: XCTestCase {
    private var files: EmakiSampleShelf!
    private var shelf: EmakiShelf { files.shelf }
    private let painting = EmakiSample.painting()

    override func setUp() { files = EmakiSampleShelf() }
    override func tearDown() { files.clean() }

    func testKeptPicture_comesBackWithItsOwners() throws {
        shelf.keep(painting, of: 330, key: "a", edition: 0)
        let back = try XCTUnwrap(shelf.painting(of: 330, key: "a"))
        XCTAssertEqual([back.image.width, back.image.height], [100, 150])
        XCTAssertEqual(back.owners.data, painting.owners.data)
        XCTAssertEqual(back.owners.owner(x: 0.05, y: 0.05), .walk(0))
        XCTAssertNil(shelf.painting(of: 330, key: "b"))
        XCTAssertNil(shelf.painting(of: 331, key: "a"))
    }

    func testNewPicture_takesThePlaceOfTheOldOne() {
        shelf.keep(painting, of: 330, key: "a", edition: 0)
        shelf.keep(painting, of: 33, key: "a", edition: 0)
        shelf.keep(painting, of: 330, key: "b", edition: 0)
        XCTAssertEqual(files.pictures, ["330_b", "33_a"])
    }

    func testDamagedPicture_isPaintedAgain() throws {
        shelf.keep(painting, of: 330, key: "a", edition: 0)
        try Data("not a picture".utf8).write(to: shelf.folder.appending(path: "330_a"))
        XCTAssertNil(shelf.painting(of: 330, key: "a"))
    }

    func testKey_changesWithThePictureAndTheBrush() throws {
        var composition = try EmakiFixtures.composition("lakes")
        let key = try XCTUnwrap(EmakiShelf.key(composition, brush: 1))
        XCTAssertEqual(EmakiShelf.key(try EmakiFixtures.composition("lakes"), brush: 1), key)
        XCTAssertNotEqual(EmakiShelf.key(composition, brush: 2), key)
        composition.month.visits += 1
        XCTAssertNotEqual(EmakiShelf.key(composition, brush: 1), key)
        composition.month.temperature = .nan
        XCTAssertNil(EmakiShelf.key(composition, brush: 1))
    }

    // MARK: - Forgetting

    func testForgetting_takesOnlyTheMoonOfTheWalk() {
        for moon in [329, 330, 331] { shelf.keep(painting, of: moon, key: "a", edition: 0) }
        shelf.keep(["photo": [[1, 2, 3]]], edition: 0)
        let shared = shelf.share(Data([1]), named: "Cold Moon", edition: 0)
        XCTAssertEqual(shared?.lastPathComponent, "Cold Moon.png")
        shelf.forget(walksFrom: [EmakiWalks.day(3, of: 330)])
        XCTAssertEqual(files.pictures, ["329_a", "331_a"])
        XCTAssertEqual(shelf.colors(), [:])
        XCTAssertFalse(FileManager.default.fileExists(atPath: shared?.path ?? ""))
    }

    /// The picture was begun when the walk was still there, and ends after it was archived.
    func testPictureBegunBeforeForgetting_isNotKept() {
        let edition = shelf.edition
        shelf.forget(walksFrom: [EmakiWalks.day(3, of: 330)])
        shelf.keep(painting, of: 330, key: "a", edition: edition)
        shelf.keep(["photo": [[1, 2, 3]]], edition: edition)
        var ledger = EmakiLedger()
        ledger[330] = .init(scene: .lakes, visitor: nil, walks: 1, brush: 1)
        shelf.keep(ledger, edition: edition)
        XCTAssertEqual(files.pictures, [])
        XCTAssertEqual(shelf.colors(), [:])
        XCTAssertEqual(shelf.ledger(), EmakiLedger())
        XCTAssertNil(shelf.share(Data([1]), named: "Cold Moon", edition: edition))
        shelf.keep(ledger, edition: shelf.edition)
        XCTAssertEqual(shelf.ledger(), ledger)
    }

    func testForgettingEverything_leavesNothing() {
        shelf.keep(painting, of: 330, key: "a", edition: 0)
        var ledger = EmakiLedger()
        ledger[330] = .init(scene: .lakes, visitor: nil, walks: 1, brush: 1)
        shelf.keep(ledger, edition: 0)
        shelf.forgetEverything()
        XCTAssertFalse(FileManager.default.fileExists(atPath: shelf.folder.path))
        XCTAssertEqual(shelf.ledger(), EmakiLedger())
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiSampleShelf.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiShelfTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiShelfTests
```

Expected: the build fails with "cannot find type 'EmakiShelf' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiShelf.swift`:

```swift
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Keeps pictures, photo colors and the ledger on disk, and forgets them when a walk goes.
/// A picture holds the shapes of routes, so it is as private as they are.
final class EmakiShelf: @unchecked Sendable {
    static let standard = EmakiShelf(folder: URL.cachesDirectory.appending(path: "Emaki"), ledgerFile: .standard)

    let folder: URL
    let ledgerFile: EmakiLedgerFile
    private let lock = NSLock()
    private var forgettings = 0

    init(folder: URL, ledgerFile: EmakiLedgerFile) {
        self.folder = folder
        self.ledgerFile = ledgerFile
    }

    /// Goes up whenever something is forgotten. Work begun in an earlier edition may still hold it, so it is not kept.
    var edition: Int { lock.withLock { forgettings } }

    /// Changes with anything that would change the picture. Nil when the composition cannot be painted.
    static func key(_ composition: EmakiComposition, brush: Int) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(composition) else { return nil }
        return "\(brush)-" + SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Pictures

    func painting(of moon: Int, key: String) -> EmakiPainting? {
        guard let data = try? Data(contentsOf: file(moon, key)), data.count > EmakiOwnerMap.byteCount,
              let owners = EmakiOwnerMap(data.prefix(EmakiOwnerMap.byteCount)),
              let source = CGImageSourceCreateWithData(data.dropFirst(EmakiOwnerMap.byteCount) as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return EmakiPainting(image: image, owners: owners)
    }

    func keep(_ painting: EmakiPainting, of moon: Int, key: String, edition: Int) {
        guard let picture = Self.encoded(painting.image) else { return }
        write(painting.owners.data + picture, to: file(moon, key), edition: edition) { self.removePictures(of: [moon]) }
    }

    private func file(_ moon: Int, _ key: String) -> URL { folder.appending(path: "\(moon)_\(key)") }

    private static func encoded(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let to = CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(to) ? data as Data : nil
    }

    // MARK: - Photo colors

    private var colorsFile: URL { folder.appending(path: "colors.json") }

    /// By photo identifier. Kept because a photo that has moved to iCloud can no longer be read.
    func colors() -> [String: [[Double]]] {
        guard let data = try? Data(contentsOf: colorsFile) else { return [:] }
        return (try? JSONDecoder().decode([String: [[Double]]].self, from: data)) ?? [:]
    }

    func keep(_ colors: [String: [[Double]]], edition: Int) {
        guard let data = try? JSONEncoder().encode(colors) else { return }
        write(data, to: colorsFile, edition: edition)
    }

    // MARK: - Pictures to share

    /// Where a picture waits for the share sheet, so that it is forgotten with the others.
    func share(_ png: Data, named name: String, edition: Int) -> URL? {
        let url = folder.appending(path: "Shared/\(name).png")
        write(png, to: url, edition: edition)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: - Ledger

    func ledger() -> EmakiLedger { ledgerFile.read() }

    func keep(_ ledger: EmakiLedger, edition: Int) {
        lock.withLock {
            guard edition == forgettings else { return }
            attempt { try ledgerFile.write(ledger) }
        }
    }

    // MARK: - Forgetting

    /// Call it once the database no longer has what these walks held.
    func forget(walksFrom dates: [Date]) {
        guard !dates.isEmpty else { return }
        lock.withLock {
            forgettings += 1
            removePictures(of: Set(dates.map { LunationCalendar.lunation(containing: $0).index }))
            remove(colorsFile)
            remove(folder.appending(path: "Shared"))
        }
    }

    func forgetEverything() {
        lock.withLock {
            forgettings += 1
            remove(folder)
            attempt { try ledgerFile.delete() }
        }
    }

    private func removePictures(of moons: Set<Int>) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            if let moon = name.split(separator: "_").first.flatMap({ Int($0) }), moons.contains(moon) {
                remove(folder.appending(path: name))
            }
        }
    }

    // MARK: - Disk

    private func write(_ data: Data, to url: URL, edition: Int, before: () -> Void = {}) {
        lock.withLock {
            guard edition == forgettings else { return }
            before()
            attempt {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            }
        }
    }

    private func remove(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        attempt { try FileManager.default.removeItem(at: url) }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { print("[EmakiShelf] \(error)") }
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiShelf.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiShelfTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiShelf.swift UnitTests/Emaki/EmakiSampleShelf.swift UnitTests/Emaki/EmakiShelfTests.swift
git add Pilgrim/Models/Emaki/EmakiShelf.swift UnitTests/Emaki/EmakiSampleShelf.swift UnitTests/Emaki/EmakiShelfTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): keep paintings on disk and forget them with their walks"
```

### Task 4: Whatever removes a walk removes its pictures

**Files:**
- Modify: `Pilgrim/Models/Data/DataManager.swift`
- Modify: `Pilgrim/Models/Data/DataManager+Replace.swift`
- Modify: `Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift`
- Test: `UnitTests/Emaki/EmakiForgettingTests.swift`
- Test: `UnitTests/Emaki/EmakiLedgerTests.swift`

**Interfaces:**
- Consumes: `EmakiShelf.forget(walksFrom:)`, `.forgetEverything()`
- Produces: `DataManager.emakiShelf` (replaces `DataManager.emakiLedgerFile`), `DataManager.startDates(of: Set<UUID>, in:) throws -> [Date]`

Deleting, archiving, replacing and deleting everything each end in one place, after the database has said yes. For archiving, the registry comes first: whoever reads the walks again because of the new edition must already find the walk archived.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiForgettingTests.swift`:

```swift
import CoreStore
import XCTest
@testable import Pilgrim

/// Whatever takes a walk's route out of the database takes its pictures too.
final class EmakiForgettingTests: XCTestCase {
    private var files: EmakiSampleShelf!
    private var before: (stack: DataStack, shelf: EmakiShelf)!
    private let id = UUID()

    override func setUpWithError() throws {
        before = (DataManager.dataStack, DataManager.emakiShelf)
        files = EmakiSampleShelf()
        DataManager.emakiShelf = files.shelf
        DataManager.dataStack = DataStack(PilgrimV7.schema)
        try DataManager.dataStack.addStorageAndWait(InMemoryStore())
        UserPreferences.archivedWalkRegistry.value = [:]
        try DataManager.dataStack.perform(synchronous: { [id] transaction in
            let walk = transaction.create(Into<Walk>())
            walk._uuid .= id
            walk._startDate .= EmakiWalks.day(3, of: 330)
            walk._endDate .= EmakiWalks.day(3.1, of: 330)
            walk._distance .= 3000
        })
        for moon in [330, 331] { files.shelf.keep(EmakiSample.painting(), of: moon, key: "a", edition: 0) }
    }

    override func tearDown() {
        (DataManager.dataStack, DataManager.emakiShelf) = before
        UserPreferences.archivedWalkRegistry.value = [:]
        files.clean()
    }

    private func wait(_ work: (@escaping () -> Void) -> Void) {
        let done = expectation(description: "done")
        work { done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    func testDeletingAWalk_forgetsItsMoon() throws {
        let walk = try XCTUnwrap(DataManager.dataStack.fetchOne(From<Walk>()))
        wait { done in DataManager.deleteObject(object: walk) { _, _ in done() } }
        XCTAssertEqual(files.pictures, ["331_a"])
    }

    func testArchivingAWalk_forgetsItsMoon() {
        wait { done in
            PilgrimPackageImporter.applyArchivedEntries([ArchivedWalkFixtures.archivedWalk(id: id)], dataStack: DataManager.dataStack) { _ in done() }
        }
        XCTAssertEqual(files.pictures, ["331_a"])
        XCTAssertTrue(UserPreferences.isArchivedWalk(uuid: id))
    }

    func testReplacingAWalk_forgetsItsMoon() throws {
        let edited = NewWalk(
            workoutType: .walking, distance: 2000, steps: nil, startDate: EmakiWalks.day(3, of: 330), endDate: EmakiWalks.day(3.1, of: 330),
            isRace: false, comment: nil, isUserModified: true, finishedRecording: true, heartRates: [], routeData: [], pauses: [],
            workoutEvents: [], voiceRecordings: [], activityIntervals: [])
        edited.uuid = id
        wait { done in DataManager.replaceWalks(objects: [edited], dataStack: DataManager.dataStack) { _, _, _, _, _ in done() } }
        XCTAssertEqual(files.pictures, ["331_a"])
    }

    func testDeletingEverything_forgetsEverything() {
        wait { done in DataManager.deleteAll { _, _ in done() } }
        XCTAssertFalse(FileManager.default.fileExists(atPath: files.shelf.folder.path))
    }
}
```

`UnitTests/Emaki/EmakiLedgerTests.swift`:

```diff
diff --git a/UnitTests/Emaki/EmakiLedgerTests.swift b/UnitTests/Emaki/EmakiLedgerTests.swift
--- a/UnitTests/Emaki/EmakiLedgerTests.swift
+++ b/UnitTests/Emaki/EmakiLedgerTests.swift
@@ -37,11 +37,11 @@ final class EmakiLedgerTests: XCTestCase {
     }
 
     func testDeletingEverything_deletesTheLedger() throws {
-        let stack = DataManager.dataStack, standard = DataManager.emakiLedgerFile, emptied = expectation(description: "deleted")
-        defer { (DataManager.dataStack, DataManager.emakiLedgerFile) = (stack, standard) }
+        let stack = DataManager.dataStack, standard = DataManager.emakiShelf, emptied = expectation(description: "deleted")
+        defer { (DataManager.dataStack, DataManager.emakiShelf) = (stack, standard) }
         DataManager.dataStack = DataStack(PilgrimV7.schema)
         try DataManager.dataStack.addStorageAndWait(InMemoryStore())
-        DataManager.emakiLedgerFile = file
+        DataManager.emakiShelf = EmakiShelf(folder: file.url.deletingLastPathComponent().appending(path: "pictures"), ledgerFile: file)
         try file.write(sample)
         DataManager.deleteAll { success, _ in
             XCTAssertTrue(success)
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiForgettingTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiForgettingTests -only-testing:UnitTests/EmakiLedgerTests -only-testing:UnitTests/ArchivedWalkPrivacyTests -only-testing:UnitTests/PilgrimPackageImportTransactionTests
```

Expected: the build fails with "type 'DataManager' has no member 'emakiShelf'".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Data/DataManager.swift`:

```diff
diff --git a/Pilgrim/Models/Data/DataManager.swift b/Pilgrim/Models/Data/DataManager.swift
--- a/Pilgrim/Models/Data/DataManager.swift
+++ b/Pilgrim/Models/Data/DataManager.swift
@@ -30,7 +30,7 @@ struct DataManager {
     static var transcriptContextStore: TranscriptContextStore = .shared
 
     /// Overridden by tests.
-    static var emakiLedgerFile = EmakiLedgerFile.standard
+    static var emakiShelf = EmakiShelf.standard
 
     // MARK: - Database setup
 
@@ -788,6 +788,7 @@ struct DataManager {
     public static func deleteObject<ObjectType: DataTypeProtocol>(object: ObjectType, completion: @escaping (_ success: Bool, _ error: DataManager.DeleteError?) -> Void) {
 
         let walkUUID = (object as? Walk)?.uuid
+        let walkStart = (object as? Walk)?.startDate
 
         dataStack.perform(asynchronous: { (transaction) -> ([String], [UUID]) in
 
@@ -809,6 +810,7 @@ struct DataManager {
                 if let uuid = walkUUID {
                     UserPreferences.unmarkWalkArchived(uuid: uuid)
                 }
+                emakiShelf.forget(walksFrom: [walkStart].compactMap(\.self))
                 completion(true, nil)
             case .failure(let error):
                 completion(false, .databaseError(error: error))
@@ -855,11 +857,7 @@ struct DataManager {
                 transcriptContextStore.insertTombstones(for: allRecordingUUIDs)
                 transcriptContextStore.deleteAll()
                 UserPreferences.clearArchivedRegistry()
-                do {
-                    try emakiLedgerFile.delete()
-                } catch {
-                    print("[DataManager] Failed to delete the Emaki ledger: \(error)")
-                }
+                emakiShelf.forgetEverything()
                 UserDefaults.standard.removeObject(forKey: ThreadsDossierBuilder.moonLineDefaultsKey)
                 completion(true, nil)
             case .failure(let error):
```

`Pilgrim/Models/Data/DataManager+Replace.swift`:

```diff
diff --git a/Pilgrim/Models/Data/DataManager+Replace.swift b/Pilgrim/Models/Data/DataManager+Replace.swift
--- a/Pilgrim/Models/Data/DataManager+Replace.swift
+++ b/Pilgrim/Models/Data/DataManager+Replace.swift
@@ -50,11 +50,14 @@ extension DataManager {
 
         let validatedObjects = objects.filter { !($0 is Walk) }
 
-        dataStack.perform(asynchronous: { (transaction) -> ([Walk], Int, [UUID: [String]]) in
-            try replaceWalksInTransaction(validatedObjects, transaction: transaction)
+        dataStack.perform(asynchronous: { (transaction) -> ([Walk], Int, [UUID: [String]], [Date]) in
+            let replaced = try startDates(of: Set(validatedObjects.compactMap(\.uuid)), in: transaction)
+            let (walks, count, paths) = try replaceWalksInTransaction(validatedObjects, transaction: transaction)
+            return (walks, count, paths, replaced)
         }) { (result) in
             switch result {
-            case .success(let (createdWalks, replacedCount, capturedPaths)):
+            case .success(let (createdWalks, replacedCount, capturedPaths, replaced)):
+                emakiShelf.forget(walksFrom: replaced)
                 let walks = dataStack.fetchExisting(createdWalks)
                 let error: SaveMultipleError? = validatedObjects.count == objects.count ? nil : .notAllSaved
                 completion(true, error, walks, replacedCount, capturedPaths)
@@ -64,6 +67,11 @@ extension DataManager {
         }
     }
 
+    /// When these walks began, for whoever keeps something by date. Ask before they are deleted.
+    static func startDates(of walks: Set<UUID>, in transaction: AsynchronousDataTransaction) throws -> [Date] {
+        try walks.flatMap { id in try transaction.fetchAll(From<Walk>().where(\._uuid == id)).map { $0._startDate.value } }
+    }
+
     /// Transaction body for `replaceWalks`. Internal (not private) so tests
     /// can compose it inside a deliberately failing transaction and assert
     /// that CoreStore's rollback leaves the pre-existing walks intact.
```

`Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift`:

```diff
diff --git a/Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift b/Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift
--- a/Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift
+++ b/Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift
@@ -398,34 +398,32 @@ enum PilgrimPackageImporter {
             return
         }
 
-        dataStack.perform(asynchronous: { transaction -> ([URL], [(UUID, Date)]) in
+        dataStack.perform(asynchronous: { transaction -> ([URL], [Date]) in
 
             var capturedFileURLs: [URL] = []
-            var archivedMap: [(UUID, Date)] = []
+            let starts = try DataManager.startDates(of: Set(archived.map(\.id)), in: transaction)
             let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
 
             for payload in archived {
                 let uuid = payload.id
-                let archivedAt = Date(timeIntervalSince1970: payload.archivedAt)
-
                 if let walk = try? transaction.fetchOne(From<Walk>().where(\._uuid == uuid)),
                    let editableWalk = transaction.edit(walk) {
                     capturedFileURLs += stripHeavyData(from: editableWalk, docs: docs, in: transaction)
                 } else {
                     createStubWalk(for: payload, in: transaction)
                 }
-
-                archivedMap.append((uuid, archivedAt))
             }
 
-            return (capturedFileURLs, archivedMap)
+            return (capturedFileURLs, starts)
 
         }) { result in
             switch result {
-            case .success(let (fileURLs, archivedMap)):
-                for (uuid, archivedAt) in archivedMap {
-                    UserPreferences.markWalkArchived(uuid: uuid, archivedAt: archivedAt)
+            case .success(let (fileURLs, starts)):
+                for payload in archived {
+                    UserPreferences.markWalkArchived(uuid: payload.id, archivedAt: Date(timeIntervalSince1970: payload.archivedAt))
                 }
+                // After the registry, so that whoever reads the walks again finds them archived.
+                DataManager.emakiShelf.forget(walksFrom: starts)
                 for url in fileURLs {
                     do {
                         try FileManager.default.removeItem(at: url)
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiForgettingTests -only-testing:UnitTests/EmakiLedgerTests -only-testing:UnitTests/ArchivedWalkPrivacyTests -only-testing:UnitTests/PilgrimPackageImportTransactionTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Data/DataManager+Replace.swift Pilgrim/Models/Data/DataManager.swift Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift UnitTests/Emaki/EmakiForgettingTests.swift UnitTests/Emaki/EmakiLedgerTests.swift
git add Pilgrim/Models/Data/DataManager+Replace.swift Pilgrim/Models/Data/DataManager.swift Pilgrim/Models/Data/PilgrimPackage/PilgrimPackageImporter.swift UnitTests/Emaki/EmakiForgettingTests.swift UnitTests/Emaki/EmakiLedgerTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): forget a moon's paintings when its walk is archived, deleted or replaced"
```

### Task 5: The studio

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiStudio.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiReader.swift`
- Modify: `Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift`
- Modify: `Pilgrim/Scenes/Root/MainCoordinatorView.swift`
- Test: `UnitTests/Emaki/EmakiStudioFakes.swift`
- Test: `UnitTests/Emaki/EmakiStudioTests.swift`
- Test: `UnitTests/Emaki/EmakiReaderTests.swift`

**Interfaces:**
- Consumes: everything above, `EmakiReader`, `EmakiBook`, `EmakiPhotoLibrary`, `UserPreferences`
- Produces: `EmakiStudio.shared`, `open(now:) async throws -> EmakiRoll`, `painting(of: EmakiBook.Leaf, in: EmakiRoll) -> EmakiPainting?`, `nonisolated isResting: Bool`, `shelf`; `EmakiRoll` with `book`, `edition`, `leaf(of moon:)`, `place(of walk: UUID) -> (leaf, owner)?`; `EmakiReader.walks(in:archived:known:)`; `EmakiPhotoLibrary.has(_:)`; test helper `EmakiStudioFakes`

One actor with a queue of its own at utility priority: it reads, decides and paints one thing at a time. `isResting` can be set from anywhere and is looked at between routes and between passes over the page. Routes stay in memory once read, so after a walk only the new one is read.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiStudioFakes.swift`:

```swift
import Foundation
@testable import Pilgrim

/// A studio with made-up walks, and a painter that takes no time.
final class EmakiStudioFakes: @unchecked Sendable {
    let files = EmakiSampleShelf()
    var shelf: EmakiShelf { files.shelf }
    var walks: [EmakiWalk] = []
    var archived: Set<String> = []
    var wishes = EmakiWishes()
    /// Photos in the library, and whether their pixels are on the phone.
    var photos: [String: Bool] = [:]
    var whileReading: @Sendable () -> Void = {}
    var whilePainting: @Sendable () -> Void = {}
    private(set) var readings = 0
    private(set) var painted: [EmakiComposition] = []
    private(set) var known: [Int] = []

    func studio() -> EmakiStudio {
        EmakiStudio(shelf: shelf, sources: .init(
            walks: { [self] _, before in
                readings += 1
                known.append(before.count)
                let read = walks
                whileReading()
                return read
            },
            archived: { [self] in archived },
            wishes: { [self] in wishes },
            hasPhoto: { [self] in photos[$0] != nil },
            colors: { [self] in photos[$0] == true ? [[200, 80, 90], [250, 220, 60]] : nil },
            paint: { [self] composition in
                painted.append(composition)
                whilePainting()
                return EmakiWork.isWanted() ? EmakiSample.painting() : nil
            }))
    }
}
```

`UnitTests/Emaki/EmakiStudioTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiStudioTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private let now = EmakiWalks.day(5, of: 331)

    override func setUp() {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(330, count: 3) { $0.line = $1 == 0 ? EmakiWalks.loop : EmakiWalks.line }
            + [EmakiWalks.walk(EmakiWalks.hour(12, day: 2, of: 331))]
    }

    override func tearDown() { fakes.files.clean() }

    private func painting(_ studio: EmakiStudio, _ roll: EmakiRoll, moon: Int = 330) async throws -> EmakiPainting? {
        await studio.painting(of: try XCTUnwrap(roll.leaf(of: moon)), in: roll)
    }

    private func isCancelled(_ work: () async throws -> Void) async -> Bool {
        do { try await work() } catch { return error is CancellationError }
        return false
    }

    // MARK: - Opening

    func testOpening_decidesEveryMoonAndWritesItDown() async throws {
        let roll = try await fakes.studio().open(now: now)
        XCTAssertEqual(roll.book.leaves.map(\.moon), [330, 331])
        XCTAssertEqual(Set(fakes.shelf.ledger().entries.keys), [330], "the moon that has ended")
    }

    func testOpeningAgain_seesNewWalksAndRemembersTheOthers() async throws {
        let studio = fakes.studio()
        _ = try await studio.open(now: now)
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.hour(12, day: 3, of: 331)))
        let roll = try await studio.open(now: now)
        XCTAssertEqual(roll.leaf(of: 331)?.range.count, 2)
        XCTAssertEqual(fakes.known, [0, 4])
    }

    /// The walks were read before the archiving, and still hold the route that was taken away.
    func testWalkArchivedWhileReading_isReadAgain() async throws {
        let fakes = try XCTUnwrap(fakes), gone = fakes.walks[0]
        fakes.whileReading = {
            guard fakes.readings == 1 else { return }
            fakes.walks[0] = EmakiWalk(id: gone.id, start: gone.start, end: gone.end, km: gone.km, isReleased: true)
            fakes.shelf.forget(walksFrom: [gone.start])
        }
        let roll = try await fakes.studio().open(now: now)
        XCTAssertEqual(fakes.readings, 2)
        XCTAssertEqual(roll.book.walks.filter(\.isReleased).map(\.id), [gone.id])
        XCTAssertEqual(roll.edition, fakes.shelf.edition)
        XCTAssertEqual(fakes.known, [0, 0], "nothing remembered from before")
    }

    func testPlaceOfAWalk_isItsMoonAndItsPart() async throws {
        fakes.walks[1].isReleased = true
        let roll = try await fakes.studio().open(now: now)
        let places = fakes.walks.map { roll.place(of: $0.id) }
        XCTAssertEqual(places.map { $0?.leaf.moon }, [330, 330, 330, 331])
        XCTAssertEqual(places.map { $0?.owner }, [.walk(0), .released(0), .walk(1), .walk(0)])
        XCTAssertNil(roll.place(of: UUID()))
    }

    // MARK: - Painting

    func testPaintedMoon_isNotPaintedAgain() async throws {
        var studio = fakes.studio()
        var roll = try await studio.open(now: now)
        _ = try await painting(studio, roll)
        studio = fakes.studio()
        roll = try await studio.open(now: now)
        let again = try await painting(studio, roll)
        XCTAssertNotNil(again)
        XCTAssertEqual(fakes.painted.count, 1)
    }

    func testMarkGivenLater_paintsAgain() async throws {
        let studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        fakes.walks[0].mark = .extraordinary
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(fakes.painted.map { $0.month.walks[0].mark }, [nil, .extraordinary])
        XCTAssertEqual(fakes.files.pictures.count, 1)
    }

    func testWalkArchivedWhilePainting_leavesNoPicture() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now), shelf = fakes.shelf, start = fakes.walks[0].start
        fakes.whilePainting = { shelf.forget(walksFrom: [start]) }
        _ = try await painting(studio, roll)
        XCTAssertEqual(fakes.painted.count, 1)
        XCTAssertEqual(fakes.files.pictures, [])
        let late = try await painting(studio, roll)
        XCTAssertNil(late, "from a roll that still has the walk")
        XCTAssertEqual(fakes.painted.count, 1)
    }

    // MARK: - Photos

    func testPhotoMovedToICloud_keepsItsColorsAndADeletedOneLosesThem() async throws {
        fakes.walks[0].photos = ["a", "b"]
        fakes.photos = ["a": true, "b": true]
        var studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        fakes.photos = ["a": false]
        studio = fakes.studio()
        _ = try await painting(studio, try await studio.open(now: now))
        XCTAssertEqual(fakes.painted.map { $0.month.walks[0].photos.count }, [2, 1])
    }

    // MARK: - Resting

    func testWhileAWalkIsOn_nothingIsReadOrPainted() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        studio.isResting = true
        let refused = await isCancelled { _ = try await studio.open(now: now) }, none = try await painting(studio, roll)
        XCTAssertTrue(refused)
        XCTAssertNil(none)
        XCTAssertEqual([fakes.readings, fakes.painted.count], [1, 0])
        studio.isResting = false
        let after = try await painting(studio, roll)
        XCTAssertNotNil(after)
    }

    func testWalkBeginningWhilePainting_stopsIt() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        fakes.whilePainting = { studio.isResting = true }
        let stopped = try await painting(studio, roll)
        XCTAssertNil(stopped)
        XCTAssertEqual(fakes.files.pictures, [])
    }

    func testPainting_staysOffTheMainThread() async throws {
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        fakes.whilePainting = { XCTAssertFalse(Thread.isMainThread) }
        _ = try await painting(studio, roll)
        XCTAssertEqual(fakes.painted.count, 1)
    }

    func testCoordinator_letsTheStudioRestDuringAWalk() {
        let coordinator = MainCoordinator()
        coordinator.activeWalkViewModel = ActiveWalkViewModel()
        XCTAssertTrue(EmakiStudio.shared.isResting)
        coordinator.cancelWalk()
        XCTAssertFalse(EmakiStudio.shared.isResting)
    }
}
```

`UnitTests/Emaki/EmakiReaderTests.swift`:

```diff
diff --git a/UnitTests/Emaki/EmakiReaderTests.swift b/UnitTests/Emaki/EmakiReaderTests.swift
--- a/UnitTests/Emaki/EmakiReaderTests.swift
+++ b/UnitTests/Emaki/EmakiReaderTests.swift
@@ -135,6 +135,19 @@ final class EmakiReaderTests: XCTestCase {
         XCTAssertEqual(walk.climb, 0)
     }
 
+    /// Routes take the longest to read, and never change.
+    func testWalkReadBefore_keepsItsRouteAndShowsWhatIsNew() async throws {
+        let id = try save(fixes: EmakiWalks.fixes(EmakiWalks.straight())) { $0._favicon .= "star" }
+        var before = EmakiWalks.walk(EmakiWalks.day(3, of: 330), latitude: 12) { $0.line = EmakiWalks.loop }
+        before.id = id
+        let walk = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [], known: [id: before]).first)
+        XCTAssertEqual(walk.line, EmakiWalks.loop)
+        XCTAssertEqual(walk.latitude, 12)
+        XCTAssertEqual(walk.mark, .extraordinary)
+        let released = try await XCTUnwrapAsync(await EmakiReader.walks(in: stack, archived: [id.uuidString], known: [id: before]).first)
+        XCTAssertNil(released.line, "whatever was known, a released walk has no route")
+    }
+
     func testCancelledReading_stops() async throws {
         try save(fixes: EmakiWalks.fixes(EmakiWalks.circle()))
         let stack = try XCTUnwrap(stack)
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiStudioFakes.swift
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiStudioTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiStudioTests -only-testing:UnitTests/EmakiReaderTests
```

Expected: the build fails with "cannot find type 'EmakiStudio' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiStudio.swift`:

```swift
import Foundation
import os

/// The moons as they were when a screen opened.
struct EmakiRoll: Sendable {
    let book: EmakiBook
    /// See `EmakiShelf.edition`.
    let edition: Int

    func leaf(of moon: Int) -> EmakiBook.Leaf? { book.leaves.first { $0.moon == moon } }

    /// The moon a walk belongs to, and which part of its painting is that walk's.
    func place(of walk: UUID) -> (leaf: EmakiBook.Leaf, owner: EmakiOwner)? {
        guard let index = book.walks.firstIndex(where: { $0.id == walk }),
              let leaf = book.leaves.first(where: { $0.range.contains(index) }) else { return nil }
        let people = book.people(of: leaf)
        if let kept = people.kept.firstIndex(where: { $0.id == walk }) { return (leaf, .walk(kept)) }
        return people.released.firstIndex { $0.id == walk }.map { (leaf, .released($0)) }
    }
}

/// Reads, decides and paints, one thing at a time and away from the main thread. Rests while a walk is on.
actor EmakiStudio {
    struct Sources: Sendable {
        var walks: @Sendable (_ archived: Set<String>, _ known: [UUID: EmakiWalk]) async throws -> [EmakiWalk]
        var archived: @Sendable () -> Set<String>
        var wishes: @Sendable () -> EmakiWishes
        var hasPhoto: @Sendable (String) -> Bool
        var colors: @Sendable (String) -> [[Double]]?
        var paint: @Sendable (EmakiComposition) -> EmakiPainting?

        static let standard = Sources(
            walks: { try await EmakiReader.walks(in: DataManager.dataStack, archived: $0, known: $1) },
            archived: { Set(UserPreferences.archivedWalkRegistry.value.keys) },
            wishes: {
                let zodiac = ZodiacSystem(rawValue: UserPreferences.zodiacSystem.value) ?? .tropical
                return EmakiWishes(zodiac: UserPreferences.celestialAwarenessEnabled.value ? zodiac : nil, hemisphere: .current)
            },
            hasPhoto: { EmakiPhotoLibrary.has($0) },
            colors: { EmakiPhotoLibrary.colors(of: $0) },
            paint: { EmakiPainter.painting($0) })
    }

    static let shared = EmakiStudio(shelf: .standard, sources: .standard)

    let shelf: EmakiShelf
    private let sources: Sources
    /// Routes never change, so each is read from the database once.
    private var known: [UUID: EmakiWalk] = [:]
    private var knownEdition = 0
    private let resting = OSAllocatedUnfairLock(initialState: false)
    /// Painting takes too long for the threads that all tasks share.
    private let queue = DispatchSerialQueue(label: "org.walktalkmeditate.pilgrim.emaki", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    init(shelf: EmakiShelf, sources: Sources) {
        self.shelf = shelf
        self.sources = sources
    }

    /// While a walk is on nothing begins, and what was under way stops.
    nonisolated var isResting: Bool {
        get { resting.withLock { $0 } }
        set { resting.withLock { $0 = newValue } }
    }

    private var isWanted: @Sendable () -> Bool {
        { [resting] in !Task.isCancelled && !resting.withLock { $0 } }
    }

    /// Reads the walks as they are now and decides every moon.
    func open(now: Date = Date()) async throws -> EmakiRoll {
        try await EmakiWork.$isWanted.withValue(isWanted) {
            while true {
                try EmakiWork.check()
                let edition = shelf.edition
                if edition != knownEdition { (known, knownEdition) = ([:], edition) }
                let walks = try await sources.walks(sources.archived(), known)
                // A walk was archived or deleted in the meantime, and may be in here as it was before.
                guard edition == shelf.edition else { continue }
                known = Dictionary(walks.map { ($0.id, $0) }) { first, _ in first }
                let ledger = shelf.ledger(), book = EmakiBook(walks, ledger: ledger, wishes: sources.wishes(), now: now)
                if book.ledger != ledger { shelf.keep(book.ledger, edition: edition) }
                return EmakiRoll(book: book, edition: edition)
            }
        }
    }

    /// Nil when it cannot be painted, or is no longer wanted.
    func painting(of leaf: EmakiBook.Leaf, in roll: EmakiRoll) -> EmakiPainting? {
        EmakiWork.$isWanted.withValue(isWanted) {
            guard EmakiWork.isWanted(), roll.edition == shelf.edition else { return nil }
            let composition = roll.book.composition(of: leaf, colors: colors(of: leaf, in: roll))
            guard let key = EmakiShelf.key(composition, brush: leaf.decided.brush) else { return nil }
            if let kept = shelf.painting(of: leaf.moon, key: key) { return kept }
            guard let painting = sources.paint(composition) else { return nil }
            shelf.keep(painting, of: leaf.moon, key: key, edition: roll.edition)
            return painting
        }
    }

    private func colors(of leaf: EmakiBook.Leaf, in roll: EmakiRoll) -> (String) -> [[Double]]? {
        let photos = roll.book.people(of: leaf).kept.flatMap(\.photos).filter(sources.hasPhoto)
        guard !photos.isEmpty else { return { _ in nil } }
        var kept = shelf.colors()
        let new = photos.filter { kept[$0] == nil }
        for photo in new { kept[photo] = sources.colors(photo) }
        if new.contains(where: { kept[$0] != nil }) { shelf.keep(kept, edition: roll.edition) }
        let found = kept.filter { photos.contains($0.key) }
        return { found[$0] }
    }
}
```

`Pilgrim/Models/Emaki/EmakiReader.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiReader.swift b/Pilgrim/Models/Emaki/EmakiReader.swift
--- a/Pilgrim/Models/Emaki/EmakiReader.swift
+++ b/Pilgrim/Models/Emaki/EmakiReader.swift
@@ -4,12 +4,17 @@ import Foundation
 /// Brings walks out of the database as plain values.
 enum EmakiReader {
     /// Reads one route at a time and lets go of the database in between, so that saving a walk never waits for all of them.
-    static func walks(in stack: DataStack, archived: Set<String>) async throws -> [EmakiWalk] {
+    /// `known` are walks read before, whose routes need not be read again.
+    static func walks(in stack: DataStack, archived: Set<String>, known: [UUID: EmakiWalk] = [:]) async throws -> [EmakiWalk] {
         var walks = try await read(stack) { transaction in
             try transaction.fetchAll(From<Walk>().orderBy(.ascending(\._startDate))).compactMap { summary(of: $0, archived: archived) }
         }
         for index in walks.indices where !walks[index].isReleased {
-            try Task.checkCancellation()
+            try EmakiWork.check()
+            if let before = known[walks[index].id], !before.isReleased {
+                (walks[index].latitude, walks[index].longitude, walks[index].line) = (before.latitude, before.longitude, before.line)
+                continue
+            }
             let id = walks[index].id, fixes = try await read(stack) { try route(of: id, in: $0) }
             walks[index].latitude = fixes.first?.latitude
             walks[index].longitude = fixes.first?.longitude
```

`Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift`:

```diff
diff --git a/Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift b/Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift
--- a/Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift
+++ b/Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift
@@ -3,11 +3,18 @@ import UIKit
 
 /// Reads flower colors from photos kept with a walk. Call it off the main thread.
 enum EmakiPhotoLibrary {
+    /// False when the photo was deleted, or the walker no longer lets the app see it. Never asks for permission.
+    static func has(_ identifier: String) -> Bool { asset(identifier) != nil }
+
+    private static func asset(_ identifier: String) -> PHAsset? {
+        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
+        guard status == .authorized || status == .limited else { return nil }
+        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
+    }
+
     /// Nil when the photo is gone, lives only in iCloud, or has no color. Never asks for permission and never downloads.
     static func colors(of identifier: String) -> [[Double]]? {
-        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
-        guard status == .authorized || status == .limited,
-              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
+        guard let asset = asset(identifier) else { return nil }
         let options = PHImageRequestOptions()
         options.deliveryMode = .highQualityFormat
         options.isNetworkAccessAllowed = false
```

`Pilgrim/Scenes/Root/MainCoordinatorView.swift`:

```diff
diff --git a/Pilgrim/Scenes/Root/MainCoordinatorView.swift b/Pilgrim/Scenes/Root/MainCoordinatorView.swift
--- a/Pilgrim/Scenes/Root/MainCoordinatorView.swift
+++ b/Pilgrim/Scenes/Root/MainCoordinatorView.swift
@@ -8,7 +8,9 @@ import StoreKit
 class MainCoordinator: ObservableObject {
 
     let homeViewModel = HomeViewModel()
-    @Published var activeWalkViewModel: ActiveWalkViewModel?
+    @Published var activeWalkViewModel: ActiveWalkViewModel? {
+        didSet { EmakiStudio.shared.isResting = activeWalkViewModel != nil }
+    }
     @Published var completedSnapshot: TempWalk?
     @Published var showSealReveal = false
     @Published var sealRevealWalk: TempWalk?
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiStudio.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiStudioTests -only-testing:UnitTests/EmakiReaderTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift Pilgrim/Models/Emaki/EmakiReader.swift Pilgrim/Models/Emaki/EmakiStudio.swift Pilgrim/Scenes/Root/MainCoordinatorView.swift UnitTests/Emaki/EmakiReaderTests.swift UnitTests/Emaki/EmakiStudioFakes.swift UnitTests/Emaki/EmakiStudioTests.swift
git add Pilgrim/Models/Emaki/EmakiPhotoLibrary.swift Pilgrim/Models/Emaki/EmakiReader.swift Pilgrim/Models/Emaki/EmakiStudio.swift Pilgrim/Scenes/Root/MainCoordinatorView.swift UnitTests/Emaki/EmakiReaderTests.swift UnitTests/Emaki/EmakiStudioFakes.swift UnitTests/Emaki/EmakiStudioTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): paint off the main thread and rest while a walk is on"
```

### Task 6: What the Emaki says

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiWords.swift`
- Test: `UnitTests/Emaki/EmakiWordsTests.swift`

**Interfaces:**
- Consumes: `EmakiComposition`, `LunationCalendar.moonName`
- Produces: `EmakiWords.name(of moon:)`, `.month(of moon:)`, `.count(_:)`, `.day(_:)`, `.distance(_:in:)`, `.description(of: EmakiComposition)`

All of its words in one file. Distances follow the walker's unit. The spoken description is built from the composition, so it says only what is really in the painting.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiWordsTests.swift`:

```swift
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
                $0.visits = 9
            },
            "\(name). Lake country. Twenty-one walks. A lake you keep returning to. An owl has come.")
        XCTAssertEqual(try words("lakes") { $0.walks = []; $0.released = []; $0.rule = .noWalks }, "\(name). Bare paper and a moon. No walks.")
    }

    func testRareMoons_areSpoken() throws {
        XCTAssertTrue(try words("range") { $0.rule = .eclipse }.contains("for the eclipse"))
        XCTAssertTrue(try words("range") { $0.rule = .blueMoon }.contains("for the blue moon"))
    }

    func testDistance_followsTheWalkersUnit() {
        XCTAssertEqual(EmakiWords.distance(4.2, in: .kilometers), "4.2 km")
        XCTAssertEqual(EmakiWords.distance(4.2, in: .miles), "2.6 mi")
    }

    func testCounts() { XCTAssertEqual([0, 1, 21].map(EmakiWords.count), ["no walks", "one walk", "21 walks"]) }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiWordsTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiWordsTests
```

Expected: the build fails with "cannot find 'EmakiWords' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiWords.swift`:

```swift
import Foundation

/// Everything the Emaki says, on screen and aloud.
enum EmakiWords {
    static func name(of moon: Int) -> String { LunationCalendar.moonName(for: LunationCalendar.lunation(at: moon)) }

    /// The month of its full moon, because the same names come back every year.
    static func month(of moon: Int) -> String {
        LunationCalendar.lunation(at: moon).fullMoon.formatted(.dateTime.month(.wide).year())
    }

    static func count(_ walks: Int) -> String {
        switch walks {
        case 0: "no walks"
        case 1: "one walk"
        default: "\(walks) walks"
        }
    }

    static func day(_ date: Date) -> String { date.formatted(.dateTime.weekday(.wide).month(.wide).day()) }

    static func distance(_ km: Double, in unit: UnitLength) -> String {
        let isMiles = unit == .miles
        return String(format: isMiles ? "%.1f mi" : "%.1f km", isMiles ? km / 1.609344 : km)
    }

    // MARK: - Aloud

    /// Such as "Beaver Moon. A night of lanterns. Twenty-one walks. A lake you keep returning to. An owl has come."
    static func description(of composition: EmakiComposition) -> String {
        let month = composition.month, walks = month.walks.count + month.released.count
        var parts = [name(of: month.id)]
        parts.append(month.rule == .noWalks ? "Bare paper and a moon" : scene(composition.scene))
        switch month.rule {
        case .eclipse: parts.append("Gold on black, for the eclipse")
        case .blueMoon: parts.append("Painted all in blue, for the blue moon")
        case .noWalks, nil: break
        }
        parts.append(walks > 1 ? "\(spelled(walks)) walks" : count(walks).capitalizedFirst)
        if month.visits > 1, composition.scene != .river { parts.append("A lake you keep returning to") }
        if let visitor = month.visitor { parts.append("\(self.visitor(visitor)) has come") }
        return parts.joined(separator: ". ") + "."
    }

    private static func spelled(_ number: Int) -> String {
        NumberFormatter.localizedString(from: number as NSNumber, number: .spellOut).capitalizedFirst
    }

    static func scene(_ scene: EmakiSceneKind) -> String {
        switch scene {
        case .range: "A high range"
        case .lakes: "Lake country"
        case .river: "A river valley"
        case .lanterns: "A night of lanterns"
        case .tree: "One great tree"
        case .still: "Still water"
        case .reeds: "Reeds in wind"
        case .rain: "A bridge in rain"
        case .snow: "A snowfield"
        case .meadow: "A flower meadow"
        case .gates: "An avenue of gates"
        case .flock: "A great flock"
        }
    }

    static func visitor(_ visitor: EmakiVisitor) -> String {
        switch visitor {
        case .owl: "An owl"
        case .hare: "A hare"
        case .crane: "A crane"
        case .goose: "A wild goose"
        case .goat: "A mountain goat"
        case .crow: "A crow"
        case .frog: "A frog"
        case .fox: "A fox"
        case .kite: "A kite"
        case .dragonfly: "A dragonfly"
        case .deer: "A deer"
        case .turtle: "A turtle"
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiWords.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiWordsTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiWords.swift UnitTests/Emaki/EmakiWordsTests.swift
git add Pilgrim/Models/Emaki/EmakiWords.swift UnitTests/Emaki/EmakiWordsTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): name and describe a moon's painting"
```

### Task 7: The picture that is shared

**Files:**
- Create: `Pilgrim/Models/Emaki/EmakiPrint.swift`
- Test: `UnitTests/Emaki/EmakiPrintTests.swift`

**Interfaces:**
- Consumes: `EmakiPainting`
- Produces: `EmakiPrint.image(of:name:isFinished:) -> UIImage`, `EmakiPrint.paper: UIColor`

The painting on its paper, the moon's name in small type, and once the moon has ended a red seal with 歩, "to walk". No statistics, dates or places.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiPrintTests.swift`:

```swift
import XCTest
@testable import Pilgrim

final class EmakiPrintTests: XCTestCase {
    private func pixel(_ image: UIImage, _ x: Int, _ y: Int) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let picture = try XCTUnwrap(image.cgImage)
        context.draw(picture, in: CGRect(x: -x, y: y - picture.height + 1, width: picture.width, height: picture.height))
        return Array(bytes[0..<3])
    }

    func testSeal_comesOnlyWhenTheMoonHasEnded() throws {
        let painting = EmakiSample.painting(), size = EmakiPrint.size
        let corner = (x: Int(size.width - EmakiPrint.margin) - 68, y: Int(size.height) - 75 + 30)
        for isFinished in [true, false] {
            let image = EmakiPrint.image(of: painting, name: "Beaver Moon", isFinished: isFinished), color = try pixel(image, corner.x, corner.y)
            XCTAssertEqual(image.size, size)
            XCTAssertEqual(color[0] > 130 && color[1] < 100, isFinished, "\(color)")
        }
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiPrintTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiPrintTests
```

Expected: the build fails with "cannot find 'EmakiPrint' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Models/Emaki/EmakiPrint.swift`:

```swift
import UIKit

/// The still image that leaves the phone: the painting on its paper, the moon's name, and a seal once the moon has ended.
enum EmakiPrint {
    static let margin = 60.0
    static let size = CGSize(width: EmakiCanvas.w + margin * 2, height: EmakiCanvas.h + margin + 150)
    static let paper = UIColor(red: 0.965, green: 0.945, blue: 0.905, alpha: 1)
    private static let ink = UIColor(red: 0.17, green: 0.15, blue: 0.14, alpha: 1)
    private static let vermilion = UIColor(red: 0.70, green: 0.22, blue: 0.16, alpha: 1)

    static func image(of painting: EmakiPainting, name: String, isFinished: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            paper.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: painting.image).draw(in: CGRect(x: margin, y: margin, width: EmakiCanvas.w, height: EmakiCanvas.h))
            let middle = margin + EmakiCanvas.h + 75
            draw(name, font("CormorantGaramond-Regular", 38), ink.withAlphaComponent(0.8)) { CGPoint(x: margin, y: middle - $0.height / 2) }
            if isFinished { stamp(context.cgContext, at: CGPoint(x: size.width - margin - 72, y: middle - 36)) }
        }
    }

    /// A walker's seal: 歩, to walk.
    private static func stamp(_ context: CGContext, at corner: CGPoint) {
        let box = CGRect(origin: corner, size: CGSize(width: 72, height: 72))
        vermilion.setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 9).fill()
        draw("歩", font("HiraMinProN-W6", 50), paper) { CGPoint(x: box.midX - $0.width / 2, y: box.midY - $0.height / 2) }
    }

    private static func font(_ name: String, _ size: Double) -> UIFont { UIFont(name: name, size: size) ?? .systemFont(ofSize: size) }

    private static func draw(_ text: String, _ font: UIFont, _ color: UIColor, at place: (CGSize) -> CGPoint) {
        let text = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        text.draw(at: place(text.size()))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Models/Emaki/EmakiPrint.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiPrintTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Emaki/EmakiPrint.swift UnitTests/Emaki/EmakiPrintTests.swift
git add Pilgrim/Models/Emaki/EmakiPrint.swift UnitTests/Emaki/EmakiPrintTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): a still image to share"
```

### Task 8: The scroll

**Files:**
- Create: `Pilgrim/Scenes/Emaki/EmakiUnrolling.swift`
- Create: `Pilgrim/Scenes/Emaki/EmakiPageView.swift`
- Create: `Pilgrim/Scenes/Emaki/EmakiScrollView.swift`
- Create: `Pilgrim/Scenes/Emaki/EmakiPaintingView.swift`
- Modify: `Pilgrim/Models/Preferences/UserPreferences.swift`
- Modify: `Pilgrim/Scenes/Goshuin/GoshuinView.swift`
- Test: `UnitTests/Emaki/EmakiUnrollingTests.swift`

**Interfaces:**
- Consumes: `EmakiStudio`, `EmakiRoll`, `EmakiPart`, `EmakiWords`, `EmakiPrint`, `EmakiShelf.share`, the app's `ShareSheet` and `canvasBackground()`
- Produces: `EmakiUnrolling` (`state`, `roll`, `paintings`, `leaves`, `open(now:)`, `show(_:)`, `paint(_:)`, `picture(of:) -> URL?`, `description(of:)`); `EmakiPageView(painting:part:rest:bloom:isStill:)`; `EmakiScrollView(moon:onOpenWalk:)`; `EmakiPaintingView`; `UserPreferences.emakiHasScrolledBack`

`EmakiUnrolling` holds what is on screen: the painting in front and one on each side, never more, because each takes six megabytes. The full painting is pushed inside the sheet with a zoom, so opening a walk from it closes one sheet and not two. Touching a walk lights it. The list button offers the same walks to anyone who cannot see the painting or tell them apart.

- [ ] **Step 1: Write the failing test**

`UnitTests/Emaki/EmakiUnrollingTests.swift`:

```swift
import XCTest
@testable import Pilgrim

@MainActor
final class EmakiUnrollingTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private let now = EmakiWalks.day(5, of: 334)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = (330...334).flatMap { EmakiWalks.moon($0, count: 2) }
    }

    override func tearDown() async throws { fakes.files.clean() }

    func testMoons_areNewestFirst() async {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        XCTAssertEqual(unrolling.state, .open)
        XCTAssertEqual(unrolling.leaves.map(\.moon), [334, 333, 332, 331, 330])
        XCTAssertEqual(fakes.painted.count, 0, "nothing is painted before it is looked at")
    }

    func testLookingAtAMoon_paintsItFirstAndOneOnEachSide() async {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        await unrolling.show(332)
        XCTAssertEqual(fakes.painted.map(\.month.id), [332, 331, 333])
        await unrolling.show(330)
        XCTAssertEqual(Set(unrolling.paintings.keys), [330, 331], "the others have left memory")
    }

    func testNoWalks_isAnEmptyScroll() async {
        fakes.walks = []
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        XCTAssertEqual(unrolling.state, .empty)
    }

    func testPictureToShare_isNamedAfterTheMoon() async throws {
        let unrolling = EmakiUnrolling(studio: fakes.studio())
        await unrolling.open(now: now)
        await unrolling.show(332)
        let none = await unrolling.picture(of: 330), url = try await XCTUnwrapAsync(await unrolling.picture(of: 332))
        XCTAssertNil(none)
        XCTAssertEqual(url.lastPathComponent, "\(EmakiWords.name(of: 332)).png")
    }

    private func XCTUnwrapAsync<T>(_ value: @autoclosure () async throws -> T?) async throws -> T {
        let value = try await value()
        return try XCTUnwrap(value)
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb UnitTests UnitTests/Emaki/EmakiUnrollingTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:UnitTests/EmakiUnrollingTests
```

Expected: the build fails with "cannot find type 'EmakiUnrolling' in scope".

- [ ] **Step 3: Implement**

`Pilgrim/Scenes/Emaki/EmakiUnrolling.swift`:

```swift
import Foundation
import Observation

/// What a screen of the Emaki shows. Keeps the painting in front and one on each side, because each takes six megabytes.
@MainActor @Observable
final class EmakiUnrolling {
    enum State: Equatable { case opening, open, empty, failed }

    private(set) var state = State.opening
    private(set) var roll: EmakiRoll?
    private(set) var paintings: [Int: EmakiPainting] = [:]
    /// Working one out looks at the sky of a whole month, too slow to repeat whenever a screen is drawn.
    @ObservationIgnored private var descriptions: [Int: String] = [:]
    private let studio: EmakiStudio

    init(studio: EmakiStudio = .shared) { self.studio = studio }

    /// Newest first.
    var leaves: [EmakiBook.Leaf] { roll?.book.leaves.reversed() ?? [] }

    func description(of leaf: EmakiBook.Leaf) -> String {
        guard let roll else { return EmakiWords.name(of: leaf.moon) }
        if let known = descriptions[leaf.moon] { return known }
        let description = EmakiWords.description(of: roll.book.composition(of: leaf) { _ in nil })
        descriptions[leaf.moon] = description
        return description
    }

    func open(now: Date = Date()) async {
        do {
            let opened = try await studio.open(now: now)
            (roll, descriptions) = (opened, [:])
            state = opened.book.leaves.isEmpty ? .empty : .open
        } catch is CancellationError {
        } catch {
            print("[Emaki] Could not read the walks: \(error)")
            state = .failed
        }
    }

    /// The moon in front first, then the older one, which is where a walker is heading, then the newer.
    func show(_ moon: Int) async {
        let near = [moon, moon - 1, moon + 1]
        paintings = paintings.filter { near.contains($0.key) }
        for moon in near where paintings[moon] == nil {
            await paint(moon)
            if Task.isCancelled { return }
        }
    }

    func paint(_ moon: Int) async {
        guard let roll, let leaf = roll.leaf(of: moon) else { return }
        let painting = await studio.painting(of: leaf, in: roll)
        if let painting, !Task.isCancelled { paintings[moon] = painting }
    }

    /// Written where archiving a walk also deletes it.
    func picture(of moon: Int) async -> URL? {
        guard let roll, let leaf = roll.leaf(of: moon), let painting = paintings[moon] else { return nil }
        let shelf = studio.shelf, name = EmakiWords.name(of: moon), edition = roll.edition
        return await Task.detached(priority: .userInitiated) {
            EmakiPrint.image(of: painting, name: name, isFinished: leaf.isFinished).pngData()
                .flatMap { shelf.share($0, named: name, edition: edition) }
        }.value
    }
}
```

`Pilgrim/Scenes/Emaki/EmakiPageView.swift`:

```swift
import SwiftUI

/// One painting on its paper, whole or with a single walk lit.
struct EmakiPageView: View {
    static let paper = Color(uiColor: EmakiPrint.paper)
    static let shape = EmakiCanvas.w / EmakiCanvas.h

    let painting: EmakiPainting?
    /// See `EmakiPart`. The rest of the page stands back.
    var part: CGImage?
    /// How much of everything but the part shows.
    var rest = 0.3
    /// From 0, not yet painted, to 1. How far the ink of the part has run, or of the whole page when it has no part.
    var bloom = 1.0
    /// The ink fades in where it is instead of running.
    var isStill = false

    var body: some View {
        Self.paper
            .overlay {
                if let painting {
                    picture(painting).opacity(part == nil ? bloom : rest)
                    if let part {
                        picture(painting)
                            .mask { Image(decorative: part, scale: 1).resizable().interpolation(.high) }
                            .mask { ink }
                    }
                }
            }
            .aspectRatio(Self.shape, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private func picture(_ painting: EmakiPainting) -> some View {
        Image(decorative: painting.image, scale: 1).resizable().interpolation(.high)
    }

    @ViewBuilder private var ink: some View {
        if isStill {
            Color.white.opacity(bloom)
        } else {
            GeometryReader { page in
                let reach = page.size.height * 1.3
                RadialGradient(colors: [.white, .white, .clear], center: .center, startRadius: 0, endRadius: reach)
                    .frame(width: reach * 2, height: reach * 2)
                    .scaleEffect(bloom)
                    .position(x: page.size.width / 2, y: page.size.height * 0.75)
            }
        }
    }
}
```

`Pilgrim/Scenes/Emaki/EmakiScrollView.swift`:

```swift
import SwiftUI

/// Every moon side by side, newest first, scrolling back in time.
struct EmakiScrollView: View {
    /// Nil opens at the present.
    var moon: Int?
    let onOpenWalk: (UUID) -> Void

    @State private var unrolling = EmakiUnrolling()
    @State private var place: Int?
    @State private var opened: Int?
    @State private var hasScrolledBack = UserPreferences.emakiHasScrolledBack.value
    @Namespace private var pages

    var body: some View {
        VStack(spacing: Constants.UI.Padding.normal) {
            switch unrolling.state {
            case .opening: line("Unrolling…")
            case .empty: line("Your first walk begins the painting")
            case .failed: line("The scroll would not open")
            case .open:
                moons
                invitation
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard unrolling.state != .open else { return }
            await unrolling.open()
            place = moon ?? unrolling.leaves.first?.moon
        }
        .task(id: place) {
            if let place { await unrolling.show(place) }
        }
        .onChange(of: place) { before, now in
            guard let before, let now, now < before, !hasScrolledBack else { return }
            hasScrolledBack = true
            UserPreferences.emakiHasScrolledBack.value = true
        }
        .navigationDestination(item: $opened) { moon in
            EmakiPaintingView(unrolling: unrolling, moon: moon, onOpenWalk: onOpenWalk)
                .navigationTransition(.zoom(sourceID: moon, in: pages))
        }
    }

    private var moons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Constants.UI.Padding.normal) {
                ForEach(unrolling.leaves, id: \.moon) { leaf in
                    Button { opened = leaf.moon } label: { moonView(leaf) }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 40, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $place)
    }

    private func moonView(_ leaf: EmakiBook.Leaf) -> some View {
        VStack(spacing: Constants.UI.Padding.small) {
            EmakiPageView(painting: unrolling.paintings[leaf.moon])
                .matchedTransitionSource(id: leaf.moon, in: pages)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                .animation(.easeIn(duration: 0.6), value: unrolling.paintings[leaf.moon] != nil)
            Text(EmakiWords.name(of: leaf.moon))
                .font(Constants.Typography.displayMedium)
                .foregroundStyle(Color.ink)
            Text("\(EmakiWords.month(of: leaf.moon)) · \(EmakiWords.count(leaf.range.count))")
                .font(Constants.Typography.caption)
                .foregroundStyle(Color.fog)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unrolling.description(of: leaf))
        .accessibilityIdentifier("emaki_moon")
    }

    /// Until the walker has done it once.
    @ViewBuilder private var invitation: some View {
        if unrolling.leaves.count > 1 {
            line("Your older moons are painted too. Scroll back")
                .opacity(hasScrolledBack ? 0 : 1)
                .animation(.easeOut(duration: 0.8), value: hasScrolledBack)
                .accessibilityHidden(hasScrolledBack)
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(Constants.Typography.body).foregroundStyle(Color.fog)
    }
}
```

`Pilgrim/Scenes/Emaki/EmakiPaintingView.swift`:

```swift
import SwiftUI

/// One moon as large as the screen allows. Touching something in it finds the walk that painted it.
struct EmakiPaintingView: View {
    let unrolling: EmakiUnrolling
    let moon: Int
    let onOpenWalk: (UUID) -> Void

    @State private var found: Found?
    @State private var shared: URL?
    @State private var isSharing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Found: Equatable {
        let owner: EmakiOwner
        let walk: EmakiWalk
        let part: CGImage?
    }

    private var painting: EmakiPainting? { unrolling.paintings[moon] }
    private var leaf: EmakiBook.Leaf? { unrolling.roll?.leaf(of: moon) }

    var body: some View {
        VStack(spacing: Constants.UI.Padding.normal) {
            page
            caption.frame(height: 88, alignment: .top)
        }
        .padding(Constants.UI.Padding.normal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .canvasBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                walkMenu
                Button("Share", systemImage: "square.and.arrow.up", action: share).disabled(painting == nil || isSharing)
            }
        }
        .tint(.stone)
        .sheet(item: $shared) { ShareSheet(items: [$0]) }
    }

    private var page: some View {
        EmakiPageView(painting: painting, part: found?.part)
            .overlay {
                GeometryReader { page in
                    Color.clear.contentShape(Rectangle()).onTapGesture { touch in
                        find(painting?.owners.owner(near: touch.x / page.size.width, touch.y / page.size.height))
                    }
                }
            }
            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(leaf.map(unrolling.description) ?? "")
            .accessibilityIdentifier("emaki_painting")
    }

    // MARK: - Finding a walk

    private func find(_ owner: EmakiOwner?) {
        let next = owner.flatMap { owner in
            walk(of: owner).map { Found(owner: owner, walk: $0, part: painting.flatMap { EmakiPart.mask(of: owner, in: $0.owners) }) }
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { found = next == found ? nil : next }
    }

    private func walk(of owner: EmakiOwner) -> EmakiWalk? {
        guard let roll = unrolling.roll, let leaf else { return nil }
        let people = roll.book.people(of: leaf)
        switch owner {
        case .walk(let index): return people.kept.indices.contains(index) ? people.kept[index] : nil
        case .released(let index): return people.released.indices.contains(index) ? people.released[index] : nil
        }
    }

    @ViewBuilder private var caption: some View {
        VStack(spacing: Constants.UI.Padding.xs) {
            if let walk = found?.walk {
                Text(walk.isReleased ? "A walk you released" : EmakiWords.day(walk.start))
                    .font(Constants.Typography.displayMedium).foregroundStyle(Color.ink)
                Text(walk.isReleased ? EmakiWords.day(walk.start) : distance(walk))
                    .font(Constants.Typography.caption).foregroundStyle(Color.fog)
                if !walk.isReleased {
                    Button("Open this walk") { onOpenWalk(walk.id) }
                        .font(Constants.Typography.button).foregroundStyle(Color.stone)
                }
            } else {
                Text(EmakiWords.name(of: moon)).font(Constants.Typography.displayMedium).foregroundStyle(Color.ink)
                Text("\(EmakiWords.month(of: moon)) · \(EmakiWords.count(leaf?.range.count ?? 0))")
                    .font(Constants.Typography.caption).foregroundStyle(Color.fog)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func distance(_ walk: EmakiWalk) -> String {
        EmakiWords.distance(walk.km, in: UserPreferences.distanceMeasurementType.safeValue)
    }

    /// The same walks as in the painting, for anyone who cannot see it or cannot tell them apart.
    @ViewBuilder private var walkMenu: some View {
        if let roll = unrolling.roll, let leaf, !leaf.range.isEmpty {
            let people = roll.book.people(of: leaf)
            Menu("Walks", systemImage: "list.bullet") {
                ForEach(Array(people.kept.enumerated()), id: \.element.id) { index, walk in
                    Button("\(EmakiWords.day(walk.start)), \(distance(walk))") { find(.walk(index)) }
                }
                ForEach(Array(people.released.enumerated()), id: \.element.id) { index, walk in
                    Button("\(EmakiWords.day(walk.start)), released") { find(.released(index)) }
                }
            }
        }
    }

    // MARK: - Sharing

    private func share() {
        isSharing = true
        Task {
            shared = await unrolling.picture(of: moon)
            isSharing = false
        }
    }
}
```

`Pilgrim/Models/Preferences/UserPreferences.swift`:

```diff
diff --git a/Pilgrim/Models/Preferences/UserPreferences.swift b/Pilgrim/Models/Preferences/UserPreferences.swift
--- a/Pilgrim/Models/Preferences/UserPreferences.swift
+++ b/Pilgrim/Models/Preferences/UserPreferences.swift
@@ -94,6 +94,9 @@ struct UserPreferences {
         defaultValue: [:]
     )
 
+    /// The scroll invites to its older moons until someone has gone there.
+    static let emakiHasScrolledBack = UserPreference.Required<Bool>(key: "emakiHasScrolledBack", defaultValue: false)
+
     static let dynamicVoiceEnabled = UserPreference.Required<Bool>(key: "dynamicVoiceEnabled", defaultValue: true)
     static let autoTranscribe = UserPreference.Required<Bool>(key: "autoTranscribe", defaultValue: false)
     static let threadsAfterWalks = UserPreference.Required<Bool>(key: "threadsAfterWalks", defaultValue: true)
```

`Pilgrim/Scenes/Goshuin/GoshuinView.swift`:

```diff
diff --git a/Pilgrim/Scenes/Goshuin/GoshuinView.swift b/Pilgrim/Scenes/Goshuin/GoshuinView.swift
--- a/Pilgrim/Scenes/Goshuin/GoshuinView.swift
+++ b/Pilgrim/Scenes/Goshuin/GoshuinView.swift
@@ -17,6 +17,9 @@ struct GoshuinView: View {
         self.honorArrivalCounts = counts.honorArrivals
     }
 
+    private enum Page: String, CaseIterable { case seals = "Seals", emaki = "Emaki" }
+
+    @State private var page = Page.seals
     @State private var activeFilter: WalkFavicon?
     @State private var shareURL: URL?
     @Environment(\.dismiss) private var dismiss
@@ -35,9 +38,16 @@ struct GoshuinView: View {
     var body: some View {
         NavigationStack {
             VStack(spacing: 0) {
-                filterBar
-                bookContent
-                shareButton
+                pageBar
+                switch page {
+                case .seals:
+                    filterBar
+                    bookContent
+                    shareButton
+                case .emaki:
+                    EmakiScrollView(onOpenWalk: open)
+                        .padding(.vertical, Constants.UI.Padding.normal)
+                }
             }
             .canvasBackground()
             .navigationTitle("Goshuin")
@@ -55,6 +65,24 @@ struct GoshuinView: View {
         }
     }
 
+    private var pageBar: some View {
+        HStack(spacing: Constants.UI.Padding.big) {
+            ForEach(Page.allCases, id: \.self) { each in
+                Button(each.rawValue) { page = each }
+                    .font(Constants.Typography.heading)
+                    .foregroundStyle(page == each ? Color.ink : Color.fog)
+                    .accessibilityAddTraits(page == each ? .isSelected : [])
+            }
+        }
+        .padding(.top, Constants.UI.Padding.small)
+    }
+
+    /// The sheet has to be gone before the summary can come.
+    private func open(_ walk: UUID) {
+        dismiss()
+        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onSelectWalk(walk) }
+    }
+
     // MARK: - Filter Bar
 
     private var filterBar: some View {
@@ -109,12 +137,7 @@ struct GoshuinView: View {
                             globalStartIndex: pageIndex * 6,
                             arrivalCounts: arrivalCounts,
                             honorArrivalCounts: honorArrivalCounts,
-                            onSelectWalk: { uuid in
-                                dismiss()
-                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
-                                    onSelectWalk(uuid)
-                                }
-                            }
+                            onSelectWalk: open
                         )
                         .padding(.horizontal, Constants.UI.Padding.normal)
                     }
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Scenes/Emaki/EmakiUnrolling.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Scenes/Emaki/EmakiPageView.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Scenes/Emaki/EmakiScrollView.swift
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Scenes/Emaki/EmakiPaintingView.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:UnitTests/EmakiUnrollingTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/Preferences/UserPreferences.swift Pilgrim/Scenes/Emaki/EmakiPageView.swift Pilgrim/Scenes/Emaki/EmakiPaintingView.swift Pilgrim/Scenes/Emaki/EmakiScrollView.swift Pilgrim/Scenes/Emaki/EmakiUnrolling.swift Pilgrim/Scenes/Goshuin/GoshuinView.swift UnitTests/Emaki/EmakiUnrollingTests.swift
git add Pilgrim/Models/Preferences/UserPreferences.swift Pilgrim/Scenes/Emaki/EmakiPageView.swift Pilgrim/Scenes/Emaki/EmakiPaintingView.swift Pilgrim/Scenes/Emaki/EmakiScrollView.swift Pilgrim/Scenes/Emaki/EmakiUnrolling.swift Pilgrim/Scenes/Goshuin/GoshuinView.swift UnitTests/Emaki/EmakiUnrollingTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): a second page beside the seals, with every moon"
```

### Task 9: The card after a walk

**Files:**
- Create: `Pilgrim/Scenes/Emaki/EmakiCard.swift`
- Modify: `Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift`
- Modify: `Pilgrim/Scenes/Root/MainTabView.swift`
- Modify: `Pilgrim/Models/DebugDataSeeder.swift`
- Test: `ScreenshotTests/EmakiPathTests.swift`

**Interfaces:**
- Consumes: `EmakiUnrolling`, `EmakiPageView`, `EmakiScrollView`, `EmakiPart`
- Produces: `EmakiCard(walk:isNew:changes:)`, `EmakiSheet(moon:from:)`, `WalkSummaryView(walk:isNew:showsEmaki:onWalkAgain:)`

A walk just finished inks itself in, alone on the paper, and then the moon arrives around it. That runs once, and only when the card is in view, because it sits near the end of a long page. With Reduce Motion both fade in. An older walk is shown lit, with the rest standing back. A summary opened from the scroll has no card of its own, or summaries and scrolls could open each other without end. The test walks the whole path in the app, so the debug walks get shapes.

- [ ] **Step 1: Write the failing test**

`ScreenshotTests/EmakiPathTests.swift`:

```swift
import XCTest

/// From the seals to a painting, to a walk in it, to that walk's own card, and back to the scroll.
final class EmakiPathTests: ScreenshotTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        tapTab("Journal")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Seed 32 walks"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 4)
    }

    func testFromSealsToAWalkAndBack() {
        app.buttons["goshuin_fab"].firstMatch.tap()
        app.buttons["Emaki"].firstMatch.tap()
        let moons = app.buttons.matching(identifier: "emaki_moon")
        XCTAssertTrue(moons.firstMatch.waitForExistence(timeout: 20))
        app.swipeLeft()
        Thread.sleep(forTimeInterval: 5)
        capture("emaki_1_scroll")

        moons.element(boundBy: 1).tap()
        XCTAssertTrue(app.images["emaki_painting"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Walks"].firstMatch.tap()
        app.collectionViews.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Open this walk"].waitForExistence(timeout: 5))
        capture("emaki_2_painting")

        app.buttons["Open this walk"].tap()
        let card = app.buttons["emaki_card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the summary has a card")
        for _ in 0..<12 where !card.isHittable { app.swipeUp() }
        // It waits until half of it shows.
        app.swipeUp()
        Thread.sleep(forTimeInterval: 4)
        capture("emaki_3_card")
        card.tap()
        XCTAssertTrue(moons.firstMatch.waitForExistence(timeout: 20))
    }
}
```

Register:

```bash
ruby scripts/xcode-add.rb ScreenshotTests ScreenshotTests/EmakiPathTests.swift
```

- [ ] **Step 2: Run it and watch it fail**

```bash
t -only-testing:ScreenshotTests/EmakiPathTests
```

Expected: FAIL waiting for `emaki_card`: the scroll works, and the summary has no card yet.

- [ ] **Step 3: Implement**

`Pilgrim/Scenes/Emaki/EmakiCard.swift`:

```swift
import CoreStore
import SwiftUI

/// The moon a walk belongs to, near the end of its summary.
struct EmakiCard: View {
    let walk: UUID
    /// Just walked: it inks itself in, once.
    let isNew: Bool
    /// What the walker may change on the same screen, such as the mark. The painting follows.
    let changes: [String]

    @State private var unrolling = EmakiUnrolling()
    @State private var painting: EmakiPainting?
    @State private var part: CGImage?
    @State private var bloom = 0.0
    @State private var rest = 0.0
    @State private var isInView = false
    @State private var isHidden = false
    @State private var showsScroll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var place: (leaf: EmakiBook.Leaf, owner: EmakiOwner)? { unrolling.roll?.place(of: walk) }

    var body: some View {
        if !isHidden {
            Button { showsScroll = true } label: { card }
                .buttonStyle(.plain)
                .allowsHitTesting(painting != nil)
                .onScrollVisibilityChange(threshold: 0.5) { isInView = $0 }
                .task(id: changes) { await paint() }
                .onChange(of: isInView && painting != nil) { _, isReady in if isReady { ink() } }
                .sheet(isPresented: $showsScroll) {
                    if let moon = place?.leaf.moon { EmakiSheet(moon: moon, from: walk) }
                }
        }
    }

    private var card: some View {
        VStack(spacing: Constants.UI.Padding.small) {
            EmakiPageView(painting: painting, part: part, rest: rest, bloom: bloom, isStill: reduceMotion)
                .padding(.horizontal, Constants.UI.Padding.big)
            Text(place.map { EmakiWords.name(of: $0.leaf.moon) } ?? " ")
                .font(Constants.Typography.displayMedium).foregroundStyle(Color.ink)
            Text(painting == nil ? "The ink is still wet" : isNew ? "Today’s walk is in it now" : "This walk’s part of the moon")
                .font(Constants.Typography.caption).foregroundStyle(Color.fog)
        }
        .padding(.vertical, Constants.UI.Padding.normal)
        .frame(maxWidth: .infinity)
        .background(Color.parchmentSecondary)
        .cornerRadius(Constants.UI.CornerRadius.normal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((place?.leaf).map(unrolling.description) ?? "This moon’s painting")
        .accessibilityHint("Opens the scroll")
        .accessibilityIdentifier("emaki_card")
    }

    private func paint() async {
        await unrolling.open()
        if Task.isCancelled { return }
        guard let place else { return isHidden = true }
        await unrolling.paint(place.leaf.moon)
        if Task.isCancelled { return }
        guard let new = unrolling.paintings[place.leaf.moon] else { return isHidden = true }
        // Together, or the whole painting would show for a moment before the walk does.
        (painting, part) = (new, EmakiPart.mask(of: place.owner, in: new.owners))
    }

    /// The walk first, alone on the paper, and then the moon around it.
    private func ink() {
        guard bloom == 0 else { return }
        withAnimation(.easeOut(duration: reduceMotion ? 0.8 : 2.6)) { bloom = 1 }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.8 : 2.2).delay(reduceMotion || !isNew ? 0 : 1.6)) { rest = isNew ? 1 : 0.3 }
    }
}

/// The scroll, opened from a walk.
struct EmakiSheet: View {
    let moon: Int
    /// Opening this one again only closes the scroll.
    let from: UUID

    @State private var opened: Walk?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EmakiScrollView(moon: moon) { id in
                if id == from { return dismiss() }
                opened = try? DataManager.dataStack.fetchOne(From<Walk>().where(\._uuid == id))
            }
            .padding(.vertical, Constants.UI.Padding.normal)
            .canvasBackground()
            .navigationTitle("Emaki")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(Constants.Typography.button).foregroundStyle(Color.stone)
                }
            }
        }
        // Without its own card, or summaries and scrolls could open each other without end.
        .sheet(item: $opened) { WalkSummaryView(walk: $0, showsEmaki: false) }
    }
}
```

`Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift`:

```diff
diff --git a/Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift b/Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift
--- a/Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift
+++ b/Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift
@@ -27,8 +27,14 @@ struct WalkSummaryView: View {
     @State private var transcriptions: [UUID: String] = [:]
     @State private var selectedFavicon: WalkFavicon?
     @State private var showPrompts = false
-    init(walk: WalkInterface, onWalkAgain: ((WalkInterface) -> Void)? = nil) {
+    private let isNew: Bool
+    private let showsEmaki: Bool
+
+    /// `isNew` when it was walked just now.
+    init(walk: WalkInterface, isNew: Bool = false, showsEmaki: Bool = true, onWalkAgain: ((WalkInterface) -> Void)? = nil) {
         self.walk = walk
+        self.isNew = isNew
+        self.showsEmaki = showsEmaki
         self.onWalkAgain = onWalkAgain
         self.walkTurning = TurningDayService.turning(for: walk.startDate, hemisphere: .current)
         self.cachedSeekSummary = SeekSummaryModel.summaryData(for: walk)
@@ -129,6 +135,11 @@ struct WalkSummaryView: View {
                         WalkLightReadingCard(reading: reading)
                             .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.97)))
                     }
+                    if showsEmaki, revealPhase == .revealed, let id = walk.uuid {
+                        EmakiCard(
+                            walk: id, isNew: isNew,
+                            changes: [selectedFavicon?.rawValue ?? ""] + photoCandidates.filter(\.isPinned).map(\.localIdentifier))
+                    }
                     shareCard
                 }
                 .padding(Constants.UI.Padding.normal)
```

`Pilgrim/Scenes/Root/MainTabView.swift`:

```diff
diff --git a/Pilgrim/Scenes/Root/MainTabView.swift b/Pilgrim/Scenes/Root/MainTabView.swift
--- a/Pilgrim/Scenes/Root/MainTabView.swift
+++ b/Pilgrim/Scenes/Root/MainTabView.swift
@@ -49,7 +49,7 @@ struct MainTabView: View {
         .sheet(item: $coordinator.completedSnapshot, onDismiss: {
             coordinator.handleSummaryDismiss()
         }) { snapshot in
-            WalkSummaryView(walk: snapshot, onWalkAgain: { coordinator.walkAgain($0) })
+            WalkSummaryView(walk: snapshot, isNew: true, onWalkAgain: { coordinator.walkAgain($0) })
                 .constellationDecorated(nebulae: false)
         }
         .sheet(isPresented: $coordinator.honorWaysPresented, onDismiss: coordinator.promotePendingHonorWay) {
```

`Pilgrim/Models/DebugDataSeeder.swift`:

```diff
diff --git a/Pilgrim/Models/DebugDataSeeder.swift b/Pilgrim/Models/DebugDataSeeder.swift
--- a/Pilgrim/Models/DebugDataSeeder.swift
+++ b/Pilgrim/Models/DebugDataSeeder.swift
@@ -72,6 +72,21 @@ enum DebugDataSeeder {
         WalkSpec(daysAgo: 1, hour: 10, distanceMeters: 4500, durationMinutes: 70, latitude: 34.6937, longitude: 135.5023, talkMinutes: 10, meditateMinutes: 8),
     ]
 
+    /// A shape for each walk: two of three go around, the others wander one way.
+    private static func route(of spec: WalkSpec, from start: Date) -> [TempRouteDataSample] {
+        let turn = Double(spec.daysAgo % 7), size = spec.distanceMeters / 7 / 111_320, isLoop = spec.daysAgo % 3 != 0
+        return (0...150).map { step in
+            let part = Double(step) / 150, angle = part * 2 * .pi
+            let reach = size * (1 + 0.28 * sin(2 * angle + turn) + 0.16 * cos(3 * angle + 2 * turn))
+            let east = isLoop ? reach * cos(angle) : size * 5 * part
+            let north = isLoop ? reach * sin(angle) * 0.7 : size * (0.6 * sin(1.5 * angle + turn) + 0.3 * sin(4 * angle))
+            return TempRouteDataSample(
+                uuid: nil, timestamp: start.addingTimeInterval(part * spec.durationMinutes * 60),
+                latitude: spec.latitude + north, longitude: spec.longitude + east, altitude: 80 + 60 * sin(angle + turn),
+                horizontalAccuracy: 5, verticalAccuracy: 3, speed: spec.distanceMeters / (spec.durationMinutes * 60), direction: 0)
+        }
+    }
+
     static func seed(completion: @escaping (Int) -> Void) {
         let calendar = Calendar.current
         let now = Date()
@@ -88,18 +103,6 @@ enum DebugDataSeeder {
 
             let endDate = adjustedStart.addingTimeInterval(spec.durationMinutes * 60)
 
-            let routeSample = TempRouteDataSample(
-                uuid: nil,
-                timestamp: adjustedStart,
-                latitude: spec.latitude,
-                longitude: spec.longitude,
-                altitude: 50 + Double.random(in: -30...100),
-                horizontalAccuracy: 5,
-                verticalAccuracy: 3,
-                speed: spec.distanceMeters / (spec.durationMinutes * 60),
-                direction: Double.random(in: 0..<360)
-            )
-
             var voiceRecordings: [TempV4.VoiceRecording] = []
             if spec.talkMinutes > 0 {
                 let talkStart = adjustedStart.addingTimeInterval(spec.durationMinutes * 60 * 0.2)
@@ -137,7 +140,7 @@ enum DebugDataSeeder {
                 isUserModified: false,
                 finishedRecording: true,
                 heartRates: [],
-                routeData: [routeSample],
+                routeData: route(of: spec, from: adjustedStart),
                 pauses: [],
                 workoutEvents: [],
                 voiceRecordings: voiceRecordings,
```

Register:

```bash
ruby scripts/xcode-add.rb Pilgrim Pilgrim/Scenes/Emaki/EmakiCard.swift
```

- [ ] **Step 4: Run it and watch it pass**

```bash
t -only-testing:ScreenshotTests/EmakiPathTests
```

Expected: PASS

- [ ] **Step 5: Commit**

```bash
swiftlint lint --quiet Pilgrim/Models/DebugDataSeeder.swift Pilgrim/Scenes/Emaki/EmakiCard.swift Pilgrim/Scenes/Root/MainTabView.swift Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift ScreenshotTests/EmakiPathTests.swift
git add Pilgrim/Models/DebugDataSeeder.swift Pilgrim/Scenes/Emaki/EmakiCard.swift Pilgrim/Scenes/Root/MainTabView.swift Pilgrim/Scenes/WalkSummary/WalkSummaryView.swift ScreenshotTests/EmakiPathTests.swift Pilgrim.xcodeproj/project.pbxproj
git commit -m "feat(emaki): today's walk inks itself into the moon"
```

### Task 10: Prove it whole

**Files:**
- Modify: `docs/superpowers/plans/2026-12-22-emaki-3-scroll.md` (results)

- [ ] **Step 1: Run every unit test**

```bash
t -parallel-testing-enabled YES -parallel-testing-worker-count 2 -skip-testing:ScreenshotTests -skip-testing:UnitTests/NLAssetWarmupTests
```

Expected: no failures. The 85 reference pictures are part of it, and prove that being stoppable changed no painting.

- [ ] **Step 2: Lint the whole repository**

```bash
swiftlint lint --quiet | grep -i emaki
```

Expected: nothing.

- [ ] **Step 3: Look at it**

Run the app in the simulator, in light and dark, on an iPhone 17 Pro and an iPhone SE (3rd generation). In the Journal, the ladybug menu seeds walks. Check:

| Where | What to see |
|---|---|
| Goshuin, Emaki | The present moon in the middle, its neighbors at the edges, and a line inviting to scroll back that goes after the first time |
| A painting | Touching water lights one walk. Touching bare paper lets the mist lift |
| An archived walk | "A walk you released" and its date, with no way to open it |
| Share | The seal on moons that have ended, and none on the present one |
| End a short walk in the simulator (Features, Location, City Run) | The card inks in when scrolled to, once |
| The same with Reduce Motion | It fades in |
| VoiceOver on a moon | Its name, scene, number of walks, and who came |

- [ ] **Step 4: Measure on a phone**

This needs a phone, connected and running a Release build. Prefer one without the owner's real walks. If it holds them, ask the owner first, because a development build replaces the App Store copy. On an iPhone SE (3rd generation), or the slowest phone at hand:

```bash
xcodebuild test -workspace Pilgrim.xcworkspace -scheme Pilgrim -configuration Release -destination 'platform=iOS,name=<phone>' -only-testing:UnitTests/EmakiSpeedTests ENABLE_TESTABILITY=YES
```

| Measure | Must be |
|---|---|
| One painting | Under 2 seconds |
| Opening the scroll with 200 walks for the first time | Under 5 seconds |
| Memory while scrolling through twelve moons | Under 80 MB more than before |

If opening takes longer, keep each walk's `EmakiLine` on the shelf between launches, forgotten with the walk. That is a change of its own, with its own tests. If a painting takes longer, stop and ask: the way it is painted would have to change.

- [ ] **Step 5: Write down the results and commit**

```bash
git add docs/superpowers/plans/2026-12-22-emaki-3-scroll.md
git commit -m "docs: record what plan 3 measured"
```

## What this plan leaves alone

- Everything in section 11 of the spec: a film of the painting, a widget, titles from the walker's words, one scroll for a whole pilgrimage, joined horizons, Android.
- Pictures are not part of a `.pilgrim` export. They can always be painted again.
- A picture already shared, or saved to Photos, stays where the walker put it after a walk is archived.
- If the app is killed in the instant between archiving a walk and forgetting its picture, that picture stays in the app's own cache until its moon is next looked at. It is never shown.

## Results

Built 2026-12-22 on `feat/emaki`. Step 4 of task 10 came last, once a phone was connected.

| Check | Result |
|---|---|
| Whole unit suite, iOS simulator, after the review's fixes | 2,125 tests: 2,082 passed, 0 failed, 43 skipped |
| The path through the app, and a painting opened early in the largest text | Both pass |
| SwiftLint | No Emaki warnings, none added elsewhere |
| A walk ended in the simulator | Its card says "Today's walk is in it now" and shows the moon |
| The same with Reduce Motion | Fades in where it is, in under a second |
| An archived walk | "A walk you released" and its date, with no way to open it |
| VoiceOver | The spoken labels were read by the test. Not tried with VoiceOver itself |
| Speed and memory on a phone | Measured later the same day, see the end |

A fresh reviewer read the whole range. Five things were fixed, each with a test that failed first, so the code now differs from the listings above:

- A moon opened before it was painted stayed blank. The large page now asks for its own painting (`EmakiUnrolling.look(at:)`).
- A walk archived by an import stayed on a screen that was open. The shelf now says when it forgets (`EmakiShelf.forgot`), and open screens let go and paint again (`EmakiUnrolling.renewals`).
- Large text pushed "Open this walk" off the page.
- Touching a lit walk again did not let the mist lift.
- The colors of a deleted or removed photo stayed on disk.

Step 2 of task 8 names the wrong message: the compiler says "cannot find 'EmakiUnrolling' in scope".

### After the last review

Three more fresh reviewers and a stress run on a real export read all three plans' work together. Everything below was fixed, each with a test that failed first where a test could show it. The code differs from the listings in all three plans.

- Archiving one walk repainted up to 39 % of a finished page, and could change other moons. It now changes at most 7 %, all in its own moon (see "Remembering it" in the spec).
- Archiving one walk, or saving from the web editor, lost the colors of every photo.
- The first reading of all routes began again whenever the screen was closed too early.
- A picture that could not be written to disk was still offered for sharing.
- The visitor could not be touched, falling stars took an accent in a light sky, and the words named a lake that was not there.
- The switch between seals and Emaki covered the seals, and the card pushed the light reading down the summary.
- In the largest text on a small phone the painting shrank to a stamp. The titles now stop growing before that.

After all of it: 2,149 unit tests, 2,128 passed, 0 failed, 21 skipped because the simulator has no language model. The two path tests pass on an iPhone SE, and the thread sanitizer finds nothing.

### On a phone

iPhone SE (3rd generation), iOS 18.7.8, optimized build, 2026-12-22. The command in step 4 of task 10 cannot work, because other tests need debug-only helpers and a phone cannot see the fixtures. `EmakiSpeedTests` now says how to run it.

| What | Time |
|---|---|
| Slowest of 86 made-up months (sixty lakes) | 0.86 s, against a target of 2 s |
| Next slowest | 0.24 s |
| Ten moons of a real export, 280 walks | 0.11 to 0.23 s each |
| The same from disk | About 0.01 s each |
| First opening with all 280 walks | 1.3 to 1.6 s, then 0.07 s |
| First opening after a relaunch | 1.2 s |
| Memory through 20 paintings | Level at 96 to 99 MB, of which 84 MB is the app itself |
