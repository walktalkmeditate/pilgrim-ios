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

    /// Long enough for a busy machine that paints the walker without any optimization.
    private func wait(_ until: () -> Bool) async throws {
        for _ in 0..<3000 where !until() { try await Task.sleep(for: .milliseconds(10)) }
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

    /// At a start the walks are asked for more than once, and nobody may wait for the last answer.
    func testTheFirstAnswerIsShownAlready() async throws {
        fakes.readingTimes = [2: .seconds(1)]
        let journal = InkJournal(studio: fakes.studio())
        async let first: Void = journal.open(now: now), second: Void = journal.open(now: now)
        try await wait { journal.state == .open }
        try await wait { fakes.readings == 2 }
        XCTAssertFalse(fakes.known.isEmpty)
        let started = Date()
        _ = await (first, second)
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.5, "the second was still on its way")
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

    /// Their colors are still known, and every visit once painted the flowers, saw that they were gone, and painted again.
    func testPhotosThatAreGoneAreNotPaintedAndTakenAwayAgain() async throws {
        fakes.shelf.keep(["gone": [[200, 80, 90], [250, 220, 60]]], edition: fakes.shelf.edition)
        fakes.walks[fakes.walks.count - 2].photos = ["gone"]
        let journal = await opened(), count = try XCTUnwrap(journal.land).pageCount
        XCTAssertNil(journal.land?.places.dropLast().last?.trace)
        journal.show((count - 1)...(count - 1))
        try await wait { files.count == count }
        for _ in 0..<2 {
            await journal.open(now: now)
            XCTAssertEqual(journal.images.count, 3)
            try await Task.sleep(for: .milliseconds(150))
        }
        XCTAssertEqual(fakes.pages.count, count, "each only once")
    }

    /// Nobody waits in front of an empty page because one walk was added.
    func testThePageBeforeStaysUntilTheNewOneIsPainted() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        journal.show(last...last)
        try await wait { files.count == last + 1 }
        let before = try XCTUnwrap(journal.images[last]), painted = fakes.pages.count
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.1) }
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.day(12, of: 334)) { $0.line = EmakiWalks.loop })
        await journal.open(now: now)
        XCTAssertTrue(journal.images[last] === before)
        try await wait { fakes.pages.count > painted && journal.images[last] != nil && journal.images[last] !== before }
    }

    /// Little land lies lower with every walk, and the water would be under the words of another.
    func testAPageOnWhichSomethingMovedIsNotShown() async throws {
        fakes.walks = EmakiWalks.moon(334, count: 2) { walk, _ in walk.line = EmakiWalks.loop }
        let journal = await opened()
        let before = try XCTUnwrap(journal.land?.places.first?.up), page = Int(before / InkPage.height)
        journal.show(page...page)
        try await wait { journal.images[page] != nil }
        journal.rest()
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.day(19, of: 334)) { $0.line = EmakiWalks.loop })
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.3) }
        await journal.open(now: now)
        XCTAssertNotEqual(journal.land?.places.first?.up, before)
        XCTAssertNil(journal.images[page])
    }

    /// The moon before gets its sky then, and the trail goes around it.
    func testAPageWhoseTrailBendsIsNotShown() async throws {
        let journal = await opened(), land = try XCTUnwrap(journal.land), top = try XCTUnwrap(land.places.last).up
        let page = Int(top / InkPage.height)
        journal.show(page...page)
        try await wait { journal.images[page] != nil }
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.3) }
        fakes.walks.append(EmakiWalks.walk(EmakiWalks.day(3, of: 335)) { $0.line = EmakiWalks.loop })
        await journal.open(now: EmakiWalks.day(4, of: 335))
        XCTAssertNotEqual(journal.land?.trail(at: top + 500), land.trail(at: top + 500))
        let bent = (0..<land.pageCount).filter { journal.land?.page($0, on: .light).passes != land.page($0, on: .light).passes }
        XCTAssertFalse(bent.isEmpty)
        XCTAssertEqual(bent.filter { journal.images[$0] != nil }, [])
    }

    func testThePageThatIsSeenIsPaintedAgainFirst() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        journal.show(last...last)
        try await wait { files.count == last + 1 }
        let painted = fakes.pages.count
        fakes.walks += (16...19).map { EmakiWalks.walk(EmakiWalks.day(Double($0), of: 334)) { $0.line = EmakiWalks.loop } }
        await journal.open(now: now)
        XCTAssertGreaterThan(try XCTUnwrap(journal.land).pageCount, last + 1)
        XCTAssertNotNil(journal.images[last], "as it was")
        try await wait { fakes.pages.count > painted }
        XCTAssertEqual(fakes.pages[painted], last)
    }

    func testLargerWordsTakeEveryPageAway() async throws {
        let journal = await opened(), last = try XCTUnwrap(journal.land).pageCount - 1
        journal.show(last...last)
        try await wait { journal.images.count == 3 }
        fakes.whilePainting = { Thread.sleep(forTimeInterval: 0.3) }
        journal.use(.light, stretch: 1.5)
        XCTAssertEqual(journal.images.count, 0)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(journal.images.count, 0, "nor do they come back from the shelf")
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
