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

    func testNothingIsPaintedBeforeTheScreenSaysWhatItShows() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.pages, [])
        journal.show(last...last)
        try await wait { !fakes.pages.isEmpty }
        XCTAssertEqual(fakes.pages.first, last)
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

    /// Two readings can overlap, as when walks are imported while the Journal opens.
    func testAnOlderReadingNeverReplacesANewerOne() async throws {
        fakes.readingTimes = [1: .milliseconds(300)]
        let journal = InkJournal(studio: fakes.studio()), all = fakes.walks
        fakes.walks = Array(all.prefix(3))
        async let slow: Void = journal.open(now: now)
        try await wait { fakes.readings == 1 }
        fakes.walks = all
        await journal.open(now: now)
        await slow
        XCTAssertEqual(journal.land?.places.count, all.count)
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

    /// Whoever scrolls on without a pause still gets to see the land.
    func testScrollingOnDoesNotThrowAwayThePageUnderWay() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.05) }
        for step in 0..<20 {
            journal.show((last - step % 2)...last)
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertGreaterThanOrEqual(journal.images.count, 2)
    }

    /// A phone that goes dark every evening would otherwise paint everything twice a day.
    func testBothThemesAreKept() async throws {
        let journal = await opened(), count = try XCTUnwrap(journal.land).pageCount
        journal.show(0...0)
        try await wait { files.count == count }
        journal.use(.dark)
        try await wait { files.count == count * 2 }
        let painted = fakes.pages.count
        journal.use(.light)
        try await wait { journal.images[0] != nil }
        XCTAssertEqual(fakes.pages.count, painted)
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

    /// The land is there first. Then the photos are looked at, and only their pages are painted again.
    func testFlowersComeUpInTheColorsOfThePhotos() async throws {
        fakes.photos = ["here": true, "elsewhere": false]
        fakes.walks[5].photos = ["here"]
        fakes.walks[6].photos = ["elsewhere"]
        fakes.walks[7].photos = ["deleted"]
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        XCTAssertNil(journal.land?.places[5].trace, "nobody has looked at the photo yet")
        journal.show(last...last)
        try await wait { journal.land?.places[5].trace?.kind == .flowers }
        XCTAssertEqual(journal.land?.places[5].trace?.colors, [[200, 80, 90], [250, 220, 60]])
        XCTAssertNil(journal.land?.places[6].trace)
        XCTAssertNil(journal.land?.places[7].trace)
        try await wait { files.count == last + 1 }
    }

    /// Hundreds of photos take a while, and nobody may wait for them. What was seen is kept when the Journal is left.
    func testPhotosAreLookedAtAFewAtATimeAndRemembered() async throws {
        for index in fakes.walks.indices {
            fakes.photos["\(index)"] = true
            fakes.walks[index].photos = ["deleted", "\(index)"]
        }
        let studio = fakes.studio(), roll = try await studio.open(now: now)
        let first = await studio.flowers(in: roll, from: 0), looked = try XCTUnwrap(first)
        XCTAssertEqual(looked.found.count, EmakiStudio.photosAtOnce, "the first that is still there, and only a few")
        XCTAssertEqual(looked.next, EmakiStudio.photosAtOnce)
        XCTAssertEqual(fakes.shelf.colors().count, EmakiStudio.photosAtOnce, "kept at once")
        var next = looked.next, found = looked.found
        while let from = next {
            let more = await studio.flowers(in: roll, from: from)
            found.merge(try XCTUnwrap(more).found) { $1 }
            next = more?.next
        }
        XCTAssertEqual(found.count, fakes.walks.count)
    }

    func testInkIsOffUntilSomeoneChoosesIt() {
        UserPreferences.inkEnabled.delete()
        XCTAssertFalse(UserPreferences.inkEnabled.value)
    }
}
