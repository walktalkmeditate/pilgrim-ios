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
