import XCTest
@testable import Pilgrim

@MainActor
final class InkPathModelTests: XCTestCase {
    private var fakes: EmakiStudioFakes!
    private var now = EmakiWalks.hour(12, day: 20, of: 334)
    private let room = InkToday.Room(stand: 1560, foot: 2174, clock: 154)

    override func setUp() async throws {
        fakes = EmakiStudioFakes()
        fakes.walks = EmakiWalks.moon(334, count: 4) { walk, _ in walk.line = EmakiWalks.loop }
    }

    override func tearDown() async throws { fakes.files.clean() }

    private func made() -> (path: InkPath, journal: InkJournal) {
        let studio = fakes.studio(), journal = InkJournal(studio: studio)
        return (InkPath(journal: journal, studio: studio, now: { [unowned self] in now }), journal)
    }

    private func wait(_ until: () -> Bool) async throws {
        for _ in 0..<500 where !until() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(until())
    }

    private func opened() async throws -> (path: InkPath, journal: InkJournal) {
        let (path, journal) = made()
        path.use(.light)
        path.fit(room)
        await journal.open(now: now)
        path.refresh()
        try await wait { path.images.count == 3 }
        return (path, journal)
    }

    func testNothingIsPaintedWhileTheWalksAreRead() async throws {
        let (path, _) = made()
        path.use(.light)
        path.fit(room)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 0)
        XCTAssertNil(path.today)
    }

    func testWhatIsChosenIsPaintedFirst() async throws {
        let (path, journal) = made()
        path.mode = .honor
        path.use(.light)
        path.fit(room)
        await journal.open(now: now)
        path.refresh()
        try await wait { path.images.count == 3 }
        XCTAssertEqual(fakes.windows.map(\.today.mode), [.honor, .honor, .wander, .wander, .seek, .seek])
        XCTAssertEqual(path.images[.honor]?.count, 2)
    }

    func testAnotherChoiceIsThereAtOnce() async throws {
        let (path, _) = try await opened()
        path.mode = .seek
        XCTAssertEqual(path.today?.mode, .seek)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 6, "all three were painted before")
    }

    func testTheQuoteGoesWithTheChoice() {
        let (path, _) = made()
        for mode in [WalkMode.seek, .honor, .wander] {
            path.mode = mode
            XCTAssertTrue(mode.quotes.map { $0.replacingOccurrences(of: "\n", with: " ") }.contains(path.quote), path.quote)
        }
    }

    func testItIsPaintedAgainOnlyForAnotherLight() async throws {
        let (path, _) = try await opened()
        now += 60
        path.refresh()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(fakes.windows.count, 6)
        now += 8 * 3600
        path.refresh()
        try await wait { fakes.windows.count == 12 }
    }

    /// The water of a walk that was released must not stay on the screen.
    func testAForgottenWalkTakesThePaintingWithIt() async throws {
        let (path, _) = try await opened()
        fakes.shelf.forget(walksFrom: [now])
        try await wait { path.images.isEmpty }
    }
}
