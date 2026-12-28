import XCTest
@testable import Pilgrim

@MainActor
final class InkJournalTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private let now = EmakiWalks.day(20, of: 334)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = (330...334).flatMap { moon in EmakiWalks.moon(moon, count: 4) { walk, _ in walk.line = EmakiWalks.loop } }
    }

    override func tearDown() async throws { fakes.files.clean() }

    private func opened() async -> InkJournal {
        let journal = InkJournal(studio: fakes.studio())
        await journal.open(now: now)
        return journal
    }

    private func wait(_ until: () -> Bool) async throws {
        for _ in 0..<300 where !until() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(until())
    }

    private var files: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: fakes.shelf.folder.appending(path: "Ink").path)) ?? []).sorted()
    }

    func testWithoutWalks_itIsEmpty() async {
        fakes.walks = []
        let journal = await opened()
        XCTAssertEqual(journal.state, .empty)
    }

    func testPagesOnScreenAreReadyWithTwoOnEachSide() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        XCTAssertGreaterThan(last, 4)
        journal.show(last...last)
        try await wait { Set(journal.images.keys) == [last, last - 1, last - 2] }
        journal.show((last - 3)...(last - 3))
        try await wait { Set(journal.images.keys) == Set(max(0, last - 5)...(last - 1)) }
    }

    func testTheRestIsPaintedWhileNobodyWaits() async throws {
        let journal = await opened(), count = try XCTUnwrap(journal.land).pageCount
        journal.show((count - 1)...(count - 1))
        try await wait { files.count == count }
        XCTAssertEqual(fakes.pages, Array((0..<count).reversed()), "newest first, and each only once")
    }

    func testANewWalkRepaintsOnlyWhatItChanged() async throws {
        let journal = await opened(), land = try XCTUnwrap(journal.land)
        journal.show((land.pageCount - 1)...(land.pageCount - 1))
        try await wait { files.count == land.pageCount }
        let before = Set(files)
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.day(12, of: 334)) { $0.line = EmakiWalks.loop })
        await journal.open(now: now)
        let count = try XCTUnwrap(journal.land).pageCount
        try await wait { files.count == count && files.last != nil && Set(files) != before }
        XCTAssertGreaterThanOrEqual(before.intersection(files).count, land.pageCount - 2)
    }

    /// A page shows the shapes of routes, so none may stay behind.
    func testAReleasedWalkTakesEveryPageWithIt() async throws {
        let journal = await opened(), count = try XCTUnwrap(journal.land).pageCount
        journal.show(0...0)
        try await wait { files.count == count }
        let gone = fakes.walks[1]
        fakes.walks[1].isReleased = true
        fakes.walks[1].line = nil
        journal.rest()
        fakes.shelf.forget(walksFrom: [gone.start])
        XCTAssertEqual(files, [])
        try await wait { journal.land?.places.first { $0.walk.id == gone.id }?.hasWater == false }
    }

    func testAnotherThemePaintsAgain() async throws {
        let journal = await opened()
        journal.show(0...0)
        try await wait { journal.images[0] != nil }
        let light = journal.images[0]
        journal.use(.dark)
        XCTAssertNil(journal.images[0])
        try await wait { journal.images[0] != nil }
        XCTAssertFalse(light === journal.images[0])
    }

    func testInkIsOffUntilSomeoneChoosesIt() {
        UserPreferences.inkEnabled.delete()
        XCTAssertFalse(UserPreferences.inkEnabled.value)
    }
}
