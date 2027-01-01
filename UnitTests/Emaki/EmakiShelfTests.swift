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
        shelf.keep(["hers": [[1, 2, 3]], "others": [[4, 5, 6]]], edition: 0)
        let shared = shelf.share(Data([1]), named: "Cold Moon", edition: 0)
        XCTAssertEqual(shared?.lastPathComponent, "Cold Moon.png")
        shelf.forget(walksFrom: [EmakiWalks.day(3, of: 330)], photos: ["hers"])
        XCTAssertEqual(files.pictures, ["329_a", "331_a"])
        XCTAssertEqual(shelf.colors(), ["others": [[4, 5, 6]]])
        XCTAssertFalse(FileManager.default.fileExists(atPath: shared?.path ?? ""))
    }

    func testPictureThatCouldNotBeWritten_isNotShared() throws {
        let place = shelf.folder.appending(path: "Shared/Cold Moon.png")
        try FileManager.default.createDirectory(at: place.appending(path: "in the way"), withIntermediateDirectories: true)
        XCTAssertNil(shelf.share(Data([1]), named: "Cold Moon", edition: 0))
    }

    /// The picture was begun when the walk was still there, and ends after it was archived.
    func testPictureBegunBeforeForgetting_isNotKept() {
        let edition = shelf.edition
        shelf.forget(walksFrom: [EmakiWalks.day(3, of: 330)])
        shelf.keep(painting, of: 330, key: "a", edition: edition)
        shelf.keep(["photo": [[1, 2, 3]]], edition: edition)
        var ledger = EmakiLedger()
        ledger[330] = .init(scene: .lakes, visitor: nil, walks: [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, isDark: true, place: 0)], brush: 1)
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
        ledger[330] = .init(scene: .lakes, visitor: nil, walks: [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, isDark: true, place: 0)], brush: 1)
        shelf.keep(ledger, edition: 0)
        shelf.forgetEverything()
        XCTAssertFalse(FileManager.default.fileExists(atPath: shelf.folder.path))
        XCTAssertEqual(shelf.ledger(), EmakiLedger())
    }

    // MARK: - Routes

    func testRoutes_comeBackAsTheyWere() {
        let files = EmakiSampleShelf()
        defer { files.clean() }
        let walks = [EmakiWalks.loop, EmakiWalks.line, nil].enumerated().map { day, line in
            EmakiWalks.walk(EmakiWalks.day(Double(day + 3), of: 330), latitude: 40.123456789, longitude: -0.1) { $0.line = line }
        }
        files.shelf.keep(routes: walks, edition: files.shelf.edition)
        let routes = files.shelf.routes()
        XCTAssertEqual(walks.map { routes[$0.id]?.line }, walks.map(\.line))
        XCTAssertEqual(walks.map { routes[$0.id]?.latitude }, walks.map(\.latitude))
        XCTAssertEqual(walks.map { routes[$0.id]?.end }, walks.map(\.end))
    }

    func testRoutes_areGoneWithTheWalk() {
        let files = EmakiSampleShelf()
        defer { files.clean() }
        let walk = EmakiWalks.walk(EmakiWalks.day(3, of: 330)) { $0.line = EmakiWalks.loop }, before = files.shelf.edition
        files.shelf.keep(routes: [walk], edition: before)
        files.shelf.forget(walksFrom: [walk.start])
        XCTAssertEqual(files.shelf.routes(), [:])
        files.shelf.keep(routes: [walk], edition: before)
        XCTAssertEqual(files.shelf.routes(), [:], "nor may a reading from before bring it back")
    }

    /// A reading may be on its way while the walk goes.
    func testRoutes_areNotKeptWhileAWalkGoes() {
        let files = EmakiSampleShelf()
        defer { files.clean() }
        let walk = EmakiWalks.walk(EmakiWalks.day(3, of: 330)) { $0.line = EmakiWalks.loop }
        files.shelf.keep(routes: [walk], edition: files.shelf.edition)
        files.shelf.willForget()
        XCTAssertEqual(files.shelf.routes(), [:])
        files.shelf.keep(routes: [walk], edition: files.shelf.edition)
        XCTAssertEqual(files.shelf.routes(), [:])
        files.shelf.forget(walksFrom: [])
        files.shelf.keep(routes: [walk], edition: files.shelf.edition)
        XCTAssertEqual(files.shelf.routes().count, 1, "no walk went after all")
    }

    func testRoutes_thatAreBroken_areReadAgain() throws {
        let files = EmakiSampleShelf()
        defer { files.clean() }
        files.shelf.keep(routes: [EmakiWalks.walk(EmakiWalks.day(3, of: 330)) { $0.line = EmakiWalks.loop }], edition: files.shelf.edition)
        let file = files.shelf.folder.appending(path: "routes")
        try Data(contentsOf: file).prefix(900).write(to: file)
        XCTAssertEqual(files.shelf.routes(), [:])
    }
}
