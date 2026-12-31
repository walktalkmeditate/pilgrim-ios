import CoreLocation
import XCTest
@testable import Pilgrim

final class InkTileKeeperTests: XCTestCase {
    /// Remembers what was painted, and paints nothing.
    private final class Brush: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [InkScrollScene] = []
        var scenes: [InkScrollScene] { lock.withLock { all } }

        func paint(_ scene: InkScrollScene) -> CGImage? {
            lock.withLock { all.append(scene) }
            let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            return context?.makeImage()
        }
    }

    private let place = CLLocationCoordinate2D(latitude: 43, longitude: 0)
    private var shelf: InkHomeShelf!, brush: Brush!, now: Date!, isSaving = false

    override func setUpWithError() throws {
        (shelf, brush, isSaving) = (InkHomeShelf(folder: FileManager.default.temporaryDirectory.appending(path: "tiles-\(UUID())")), Brush(), false)
        now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-06-20T12:00:00Z"))
        shelf.note = InkHomeNote(isOn: true)
        // The figures are not what is tested here, and they take their time.
        for paper in ["light", "dark"] {
            for isNight in [false, true] {
                for pose in InkHomeShelf.Pose.all { try shelf.keep(Data([1]), at: shelf.pose(pose, paper, isNight: isNight)) }
                for visitor in InkTile.Visitor.allCases { try shelf.keep(Data([1]), at: shelf.visitor(visitor, isNight: isNight)) }
            }
        }
    }

    override func tearDownWithError() throws { if let folder = shelf.folder { try? FileManager.default.removeItem(at: folder) } }

    private func keeper(_ walk: Int = 7) -> InkTileKeeper {
        InkTileKeeper(walk: walk, isImperial: false, shelf: shelf, now: { [unowned self] in self.now }, isSaving: { [unowned self] in self.isSaving }, paint: { [brush] in brush!.paint($0) })
    }

    private func next(_ keeper: InkTileKeeper, _ meters: Double, isMeditating: Bool = false) -> InkTile {
        keeper.next(meters: meters, isMeditating: isMeditating, isSpeaking: false, seek: nil, honor: nil, near: place)
    }

    private func isThere(_ kind: InkTile.Kind, _ light: InkHomeLight, _ paper: String = "light", of walk: Int = 7, isMisty: Bool = false) -> Bool {
        shelf.scene(kind, isMisty: isMisty, paper, light, of: walk).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    func testEverythingAWalkMayNeedIsThereBeforeItBegins() async {
        let keeper = keeper()
        keeper.prepare(mode: .seek, near: place)
        await keeper.finish()
        for paper in ["light", "dark"] {
            for kind in [InkTile.Kind.home, .tree, .water, .pines, .lantern, .clearing] { XCTAssertTrue(isThere(kind, .noon, paper), "\(kind) \(paper)") }
        }
        XCTAssertTrue(isThere(.clearing, .noon, isMisty: true))
        XCTAssertFalse(isThere(.gate, .noon), "nobody walks through a gate on a Seek")
    }

    func testWhenTheLightChangesTheSceneAndTheNextOneArePaintedInIt() async {
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: place)
        await keeper.finish()
        _ = next(keeper, 100)
        await keeper.finish()
        let before = brush.scenes.count
        now += 60
        _ = next(keeper, 200)
        await keeper.finish()
        XCTAssertEqual(brush.scenes.count, before, "nothing is painted twice")
        now += 11 * 3600
        let tile = next(keeper, 300)
        await keeper.finish()
        XCTAssertEqual(tile.light, .night)
        for kind in [tile.scene.kind, tile.coming.kind, .water, .home] { XCTAssertTrue(isThere(kind, .night), "\(kind)") }
    }

    func testNobodyPaintsWithTheScreenOffAndALowBattery() async {
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: place)
        await keeper.finish()
        (isSaving, now) = (true, now + 11 * 3600)
        let before = brush.scenes.count, tile = next(keeper, 300)
        await keeper.finish()
        XCTAssertEqual(brush.scenes.count, before)
        XCTAssertEqual(
            shelf.scene(tile.scene.kind, isMisty: false, "light", closestTo: tile.light, of: 7), shelf.scene(tile.scene.kind, isMisty: false, "light", .noon, of: 7),
            "the light it was painted in stays")
    }

    func testAGateIsPaintedInEveryLightBeforeAnybodyComesToIt() async {
        let keeper = keeper()
        keeper.prepare(mode: .honor, near: place)
        await keeper.finish()
        now += 11 * 3600
        _ = next(keeper, 300)
        await keeper.finish()
        XCTAssertTrue(isThere(.gate, .noon) && isThere(.gate, .night))
    }

    func testBeforeThePhoneKnowsWhereItIsTheLastWalkSaysHowLateItIs() async throws {
        // Half past seven in the evening in June, far in the west of its time zone. By the clock it would be night.
        now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-06-21T17:30:00Z"))
        (shelf.note.latitude, shelf.note.longitude) = (43, -9)
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: nil)
        await keeper.finish()
        XCTAssertTrue(brush.scenes.allSatisfy { $0.light == .noon || $0.light == .day }, "\(Set(brush.scenes.map(\.light)))")
        XCTAssertFalse(brush.scenes.isEmpty)
    }

    func testWhatCouldNotBePaintedIsPaintedLater() async {
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: place)
        await keeper.finish()
        (isSaving, now) = (true, now + 11 * 3600)
        _ = next(keeper, 300)
        isSaving = false
        let tile = next(keeper, 310)
        await keeper.finish()
        XCTAssertTrue(isThere(tile.scene.kind, .night))
    }

    func testWhoeverStartsAtOnceHasEveryScene() async {
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: place)
        _ = next(keeper, 0)
        await keeper.finish()
        for kind in [InkTile.Kind.home, .tree, .water, .pines, .lantern] { XCTAssertTrue(isThere(kind, .noon), "\(kind)") }
    }

    func testTheWordsAreForThePictureThatIsThere() async {
        let keeper = keeper()
        keeper.prepare(mode: .wander, near: place)
        await keeper.finish()
        (isSaving, now) = (true, now + 11 * 3600)
        let tile = next(keeper, 300)
        XCTAssertEqual(tile.light, .night)
        XCTAssertFalse(InkTileView.isDark(tile, of: 7, isPhoneDark: false, shelf: shelf), "it was painted at noon")
        XCTAssertTrue(InkTileView.isDark(tile, of: 7, isPhoneDark: true, shelf: shelf))
    }

    func testPicturesOfAnotherWalkGoUnlessTheyAreStillShown() async {
        for walk in [1, 2] {
            let keeper = keeper(walk)
            keeper.prepare(mode: .wander, near: place, keeping: walk == 2 ? [1] : [])
            await keeper.finish()
        }
        XCTAssertTrue(isThere(.home, .noon, of: 1))
        let third = keeper(3)
        third.prepare(mode: .wander, near: place, keeping: [2])
        await third.finish()
        XCTAssertFalse(isThere(.home, .noon, of: 1))
        XCTAssertTrue(isThere(.home, .noon, of: 2) && isThere(.home, .noon, of: 3))
    }

    func testAnUnexpectedSceneSaysThatItWaits() {
        var waited = 0
        for walk in 1...12 {
            let keeper = keeper(walk), before = next(keeper, 600)
            _ = next(keeper, 600, isMeditating: true)
            XCTAssertEqual(keeper.isWaiting, before.coming.kind != .water)
            if keeper.isWaiting {
                waited += 1
                XCTAssertEqual(next(keeper, 600, isMeditating: true).figure, .sitting)
                XCTAssertFalse(keeper.isWaiting)
            }
        }
        XCTAssertGreaterThan(waited, 0)
    }

    func testALinkOpensOneWalkOrNone() throws {
        let walk = UUID()
        XCTAssertEqual(InkHomeLink.walk(in: InkHomeLink.walk(walk)), walk)
        XCTAssertTrue(InkHomeLink.isPath(InkHomeLink.walk(walk)))
        XCTAssertNil(InkHomeLink.walk(in: InkHomeLink.path))
        XCTAssertNil(InkHomeLink.walk(in: try XCTUnwrap(URL(string: "https://honor.pilgrimapp.org/walk/\(walk)"))))
    }

    private func paintWide(_ url: URL) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        try shelf.keep(UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 431), format: format).jpegData(withCompressionQuality: 0.8) { $0.fill(CGRect(x: 0, y: 0, width: 1000, height: 431)) }, at: url)
    }

    /// The system shows gray for a picture that is larger than the tile. On an iPhone SE that is 710 pixels, and on the watch far less.
    func testNoPictureIsLargerThanTheTile() throws {
        let url = try XCTUnwrap(shelf.scene(.home, isMisty: false, "light", .noon, of: 7))
        try paintWide(url)
        let small = try XCTUnwrap(InkTileView.image(at: url, upTo: 710)?.cgImage), whole = try XCTUnwrap(InkTileView.image(at: url, upTo: 1110)?.cgImage)
        XCTAssertEqual([small.width, small.height], [710, 306])
        XCTAssertEqual([whole.width, whole.height], [1000, 431])
        // Anything else would be kept four times as large, and an update of more than two megabytes is never shown.
        XCTAssertEqual([small, whole].map { $0.utType as String? }, ["public.jpeg", "public.jpeg"])
        XCTAssertNil(InkTileView.image(at: url.appendingPathExtension("gone"), upTo: 710))
    }

    /// The system first asks how large a tile without any width is.
    func testAPictureIsAsLargeAsItIsSeenInTheEnd() throws {
        let url = try XCTUnwrap(shelf.scene(.home, isMisty: false, "light", .noon, of: 7)), pictures = InkTileView.Pictures()
        try paintWide(url)
        XCTAssertNil(pictures(url, upTo: 0))
        XCTAssertEqual(pictures(url, upTo: 20)?.cgImage?.width, 20)
        XCTAssertEqual(pictures(url, upTo: 710)?.cgImage?.width, 710)
        XCTAssertTrue(pictures(url, upTo: 710) === pictures(url, upTo: 710), "and is read only once")
    }
}
