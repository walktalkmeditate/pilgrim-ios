import XCTest
@testable import Pilgrim

final class WayStoreTests: XCTestCase {

    private var dir: URL!
    private var store: WayStore!
    private let now = Date(timeIntervalSince1970: 2_000_000)
    private var clock = Date(timeIntervalSince1970: 2_000_000)

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        clock = Date(timeIntervalSince1970: 2_000_000)
        store = WayStore(baseDirectory: dir, now: { [unowned self] in self.clock })
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    private func way(id: String, expires: Date?) -> Way {
        Way(id: id, source: .share(id: "abc", pageURL: URL(string: "https://walk.pilgrimapp.org/abc")!),
            title: id, departedAt: now, tzIdentifier: nil, expires: expires,
            route: [WayPoint(lat: 0, lon: 0, alt: nil, t: 0), WayPoint(lat: 0, lon: 0.001, alt: nil, t: 60)],
            totalDistanceMeters: 111, theirActiveSeconds: 60, moments: [], weather: nil)
    }

    func testSaveLoadListAndBackupExclusion() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        XCTAssertEqual(store.load(id: "share:aaaaaaaaaa")?.title, "share:aaaaaaaaaa")
        XCTAssertEqual(store.list().map(\.id), ["share:aaaaaaaaaa"])
        let values = try dir.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }

    func testLinkAndRepliesSurviveMediaDeletion() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        let walk = UUID()
        try store.link(walkUUID: walk, to: "share:aaaaaaaaaa", arrival: (theirSeconds: 600, yourSeconds: 540))
        try store.setReply(wayId: "share:aaaaaaaaaa", originN: 3, relativePath: "Recordings/x/y.m4a")
        let media = store.mediaURL(for: "share:aaaaaaaaaa", relative: "audio/1.m4a")
        try FileManager.default.createDirectory(at: media.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 1024).write(to: media)
        XCTAssertGreaterThanOrEqual(store.diskUsage(id: "share:aaaaaaaaaa"), 1024)
        XCTAssertTrue(store.hasMedia(id: "share:aaaaaaaaaa"))
        store.deleteMedia(id: "share:aaaaaaaaaa")
        XCTAssertFalse(store.hasMedia(id: "share:aaaaaaaaaa"))
        XCTAssertEqual(store.wayId(forWalk: walk), "share:aaaaaaaaaa")
        XCTAssertEqual(store.wayLink(forWalk: walk), WayLink(wayId: "share:aaaaaaaaaa", theirSeconds: 600, yourSeconds: 540))
        XCTAssertEqual(store.replies(for: "share:aaaaaaaaaa"), [3: "Recordings/x/y.m4a"])
        XCTAssertEqual(store.way(forWalk: walk)?.id, "share:aaaaaaaaaa")
    }

    func testSweepFollowsTheThreeRowTable() throws {
        let past = now.addingTimeInterval(-1), future = now.addingTimeInterval(86_400)
        let ownId = "walk:\(UUID().uuidString)"
        try store.save(way(id: "share:unwalkedXX", expires: past))
        try store.save(way(id: "share:walkedXXXX", expires: past))
        try store.save(way(id: "share:liveliveli", expires: future))
        try store.save(Way(id: ownId, source: .ownWalk(UUID()), title: "own", departedAt: now, tzIdentifier: nil,
                           expires: nil, route: [], totalDistanceMeters: 0, theirActiveSeconds: 0, moments: [], weather: nil))
        try store.link(walkUUID: UUID(), to: "share:walkedXXXX", arrival: nil)
        for id in ["share:unwalkedXX", "share:walkedXXXX", "share:liveliveli"] {
            let media = store.mediaURL(for: id, relative: "audio/1.m4a")
            try FileManager.default.createDirectory(at: media.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([1]).write(to: media)
        }
        let swept = store.sweepExpired(now: now)
        XCTAssertEqual(Set(swept), ["share:unwalkedXX", "share:walkedXXXX"])
        XCTAssertNil(store.load(id: "share:unwalkedXX"), "whole folder gone")
        XCTAssertNotNil(store.load(id: "share:walkedXXXX"), "way.json kept")
        XCTAssertFalse(store.hasMedia(id: "share:walkedXXXX"), "media gone")
        XCTAssertTrue(store.hasMedia(id: "share:liveliveli"))
        XCTAssertNotNil(store.load(id: ownId))
    }

    /// The sweep's rule, applied in one pass to the stages a route no longer
    /// carries. The index is only read: a walked id keeps its link, and an
    /// unwalked one was never in the index to begin with.
    func testRetireManyFollowsTheSweepsRuleAndLeavesTheIndexAlone() throws {
        try store.save(way(id: "share:unwalkedXX", expires: nil))
        try store.save(way(id: "share:walkedXXXX", expires: nil))
        let walk = UUID()
        try writeOldIndex([walk: "share:walkedXXXX"])
        for id in ["share:unwalkedXX", "share:walkedXXXX"] {
            let media = store.mediaURL(for: id, relative: "audio/1.m4a")
            try FileManager.default.createDirectory(at: media.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([1]).write(to: media)
        }
        let indexURL = dir.appendingPathComponent("index.json")
        let before = try Data(contentsOf: indexURL)

        store.retireMany(ids: ["share:unwalkedXX", "share:walkedXXXX", "../escape"])

        XCTAssertNil(store.load(id: "share:unwalkedXX"), "whole folder gone")
        XCTAssertNotNil(store.load(id: "share:walkedXXXX"), "way.json kept")
        XCTAssertFalse(store.hasMedia(id: "share:walkedXXXX"), "media gone")
        XCTAssertEqual(store.wayLink(forWalk: walk)?.wayId, "share:walkedXXXX")
        XCTAssertEqual(try Data(contentsOf: indexURL), before, "no rewrite per id")
    }

    func testStrayFolderNamesAreIgnoredAndBadIdsRefused() throws {
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("..%2Fescape"), withIntermediateDirectories: true)
        XCTAssertTrue(store.list().isEmpty)
        XCTAssertThrowsError(try store.save(way(id: "share:../x", expires: nil)))
        XCTAssertFalse(WayStore.isValidId("index.json"))
        XCTAssertTrue(WayStore.isValidId("walk:\(UUID().uuidString)"))
    }

    func testReadPathsGuardInvalidIdsWithoutTrapping() throws {
        XCTAssertNil(store.load(id: "index.json"))
        XCTAssertEqual(store.replies(for: "../x"), [:])
        XCTAssertThrowsError(try store.link(walkUUID: UUID(), to: "../x", arrival: nil))
        XCTAssertThrowsError(try store.setReply(wayId: "../x", originN: 1, relativePath: "a"))
    }

    func testDeleteRemovesEverythingAndTheIndexLink() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        let walk = UUID()
        try store.link(walkUUID: walk, to: "share:aaaaaaaaaa", arrival: nil)
        store.delete(id: "share:aaaaaaaaaa")
        XCTAssertNil(store.load(id: "share:aaaaaaaaaa"))
        XCTAssertNil(store.wayId(forWalk: walk))
        XCTAssertEqual(store.diskUsage(of: store.list()), 0)
    }

    func testListReturnsNewestAcceptedFirst() throws {
        try store.save(way(id: "share:firstfirst", expires: nil))
        clock = clock.addingTimeInterval(60)
        try store.save(way(id: "share:secondsecd", expires: nil))
        XCTAssertEqual(store.list().map(\.id), ["share:secondsecd", "share:firstfirst"])
    }

    func testResavingAWayKeepsItsAcceptedAt() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        let firstAcceptedAt = store.acceptedAt(id: "share:aaaaaaaaaa")
        clock = clock.addingTimeInterval(60)
        let updatedWay = Way(id: "share:aaaaaaaaaa", source: .share(id: "abc", pageURL: URL(string: "https://walk.pilgrimapp.org/abc")!),
            title: "updated", departedAt: now, tzIdentifier: nil, expires: nil,
            route: [WayPoint(lat: 0, lon: 0, alt: nil, t: 0), WayPoint(lat: 0, lon: 0.001, alt: nil, t: 60)],
            totalDistanceMeters: 111, theirActiveSeconds: 60, moments: [], weather: nil)
        try store.save(updatedWay)
        let secondAcceptedAt = store.acceptedAt(id: "share:aaaaaaaaaa")
        XCTAssertEqual(firstAcceptedAt, secondAcceptedAt)
        XCTAssertEqual(firstAcceptedAt, Date(timeIntervalSince1970: 2_000_000))
        XCTAssertEqual(store.load(id: "share:aaaaaaaaaa")?.title, "updated")
    }
}

extension WayStoreTests {

    func testAWayWrittenBeforeSpansExistedStillDecodes() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let way = Way(id: "share:aaaaaaaaaa", source: .ownWalk(UUID()), title: "t", departedAt: Date(), tzIdentifier: nil, expires: nil,
                      route: [], totalDistanceMeters: 0, theirActiveSeconds: 0, moments: [], weather: nil)
        let json = try XCTUnwrap(String(data: try encoder.encode(way), encoding: .utf8))
        XCTAssertFalse(json.contains("\"spans\""), "nil spans stay off the wire")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Way.self, from: Data(json.utf8))
        XCTAssertNil(decoded.spans)
    }

    // MARK: - What a walker must never lose

    /// An own walk's Way is saved when the walk ends, so on the first honoring
    /// a reply is filed before there is any folder to file it in.
    func testAReplyIsFiledBeforeTheWayWasEverSaved() throws {
        let id = "walk:\(UUID().uuidString)"
        try store.setReply(wayId: id, originN: 2, relativePath: "Recordings/x/y.m4a")
        XCTAssertEqual(store.replies(for: id), [2: "Recordings/x/y.m4a"])
    }

    /// Up to 2.2.0 every link sat in one `index.json`, and one bad read
    /// followed by a write erased them all.
    private func writeOldIndex(_ links: [UUID: String]) throws {
        let index = Dictionary(uniqueKeysWithValues: links.map { ($0.key.uuidString, WayLink(wayId: $0.value, theirSeconds: 60, yourSeconds: nil)) })
        try JSONEncoder().encode(index).write(to: dir.appendingPathComponent("index.json"))
    }

    func testLinksFromTheOldIndexStillRead() throws {
        let old = UUID(), new = UUID()
        try writeOldIndex([old: "share:aaaaaaaaaa"])
        try store.link(walkUUID: new, to: "share:bbbbbbbbbb", arrival: nil)
        XCTAssertEqual(store.wayLink(forWalk: old), WayLink(wayId: "share:aaaaaaaaaa", theirSeconds: 60, yourSeconds: nil))
        XCTAssertEqual(store.wayId(forWalk: new), "share:bbbbbbbbbb")
    }

    func testALinkIsWrittenWhateverStateTheOldIndexIsIn() throws {
        let old = UUID(), first = UUID(), second = UUID()
        try writeOldIndex([old: "share:aaaaaaaaaa"])
        let index = dir.appendingPathComponent("index.json")
        try withUnreadable(index) {
            try store.link(walkUUID: first, to: "share:bbbbbbbbbb", arrival: nil)
            XCTAssertEqual(store.wayId(forWalk: first), "share:bbbbbbbbbb")
        }
        XCTAssertEqual(store.wayId(forWalk: old), "share:aaaaaaaaaa")

        try Data("{\"half".utf8).write(to: index)
        try store.link(walkUUID: second, to: "share:cccccccccc", arrival: nil)
        XCTAssertEqual(store.wayId(forWalk: first), "share:bbbbbbbbbb")
        XCTAssertEqual(store.wayId(forWalk: second), "share:cccccccccc")
    }

    func testDeletingAWayTakesItsLinksAndNoOthers() throws {
        let oldGone = UUID(), oldKept = UUID(), newGone = UUID(), newKept = UUID()
        try writeOldIndex([oldGone: "share:aaaaaaaaaa", oldKept: "share:bbbbbbbbbb"])
        try store.link(walkUUID: newGone, to: "share:aaaaaaaaaa", arrival: nil)
        try store.link(walkUUID: newKept, to: "share:bbbbbbbbbb", arrival: nil)

        store.delete(id: "share:aaaaaaaaaa")

        XCTAssertNil(store.wayId(forWalk: oldGone))
        XCTAssertNil(store.wayId(forWalk: newGone))
        XCTAssertEqual(store.wayId(forWalk: oldKept), "share:bbbbbbbbbb")
        XCTAssertEqual(store.wayId(forWalk: newKept), "share:bbbbbbbbbb")
    }

    func testTheSweepKeepsAWayTheOldIndexNames() throws {
        try store.save(way(id: "share:walkedXXXX", expires: now.addingTimeInterval(-1)))
        try writeOldIndex([UUID(): "share:walkedXXXX"])
        store.sweepExpired(now: now)
        XCTAssertNotNil(store.load(id: "share:walkedXXXX"))
    }

    func testRepliesThatCannotBeReadAreNeverWrittenOver() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        try store.setReply(wayId: "share:aaaaaaaaaa", originN: 1, relativePath: "a.m4a")
        try withUnreadable(dir.appendingPathComponent("share:aaaaaaaaaa/replies.json")) {
            XCTAssertThrowsError(try store.setReply(wayId: "share:aaaaaaaaaa", originN: 2, relativePath: "b.m4a"))
        }
        XCTAssertEqual(store.replies(for: "share:aaaaaaaaaa"), [1: "a.m4a"])
    }

    /// Damage doesn't heal, so refusing every later reply would lose more than
    /// it saves: the damaged file is kept beside a fresh one.
    func testDamagedRepliesAreSetAsideAndTheNextReplyStillFiles() throws {
        try store.save(way(id: "share:aaaaaaaaaa", expires: nil))
        let folder = dir.appendingPathComponent("share:aaaaaaaaaa"), damaged = Data("{\"half".utf8)
        try damaged.write(to: folder.appendingPathComponent("replies.json"))
        try store.setReply(wayId: "share:aaaaaaaaaa", originN: 2, relativePath: "b.m4a")
        XCTAssertEqual(store.replies(for: "share:aaaaaaaaaa"), [2: "b.m4a"])
        let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("replies-unreadable-") }
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(try XCTUnwrap(aside.first))), damaged)
    }

    /// With a link unread nobody can say which Ways were walked. The sharer's
    /// media still goes, as promised; what a walk may name stays.
    func testASweepThatCannotReadALinkTakesOnlyMedia() throws {
        try store.save(way(id: "share:walkedXXXX", expires: now.addingTimeInterval(-1)))
        let walk = UUID()
        try store.link(walkUUID: walk, to: "share:walkedXXXX", arrival: nil)
        let media = store.mediaURL(for: "share:walkedXXXX", relative: "audio/1.m4a")
        try FileManager.default.createDirectory(at: media.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: media)
        try withUnreadable(dir.appendingPathComponent("links/\(walk.uuidString).json")) {
            XCTAssertEqual(store.sweepExpired(now: now), ["share:walkedXXXX"])
        }
        XCTAssertNotNil(store.load(id: "share:walkedXXXX"))
        XCTAssertFalse(store.hasMedia(id: "share:walkedXXXX"))
    }

    func testASweepSparesTheWayOfAWalkStillWaitingToBeRecovered() throws {
        let past = now.addingTimeInterval(-1)
        try store.save(way(id: "share:crashedXXX", expires: past))
        try store.save(way(id: "share:unwalkedXX", expires: past))
        store.sweepExpired(now: now, crashedWalkWay: { "share:crashedXXX" })
        XCTAssertNotNil(store.load(id: "share:crashedXXX"))
        XCTAssertNil(store.load(id: "share:unwalkedXX"))
    }

    /// A damaged file never reads again, so waiting for it would keep the
    /// sharer's route and words on the phone past the day they chose.
    func testDamagedLinksDoNotStopTheSweep() throws {
        try store.save(way(id: "share:unwalkedXX", expires: now.addingTimeInterval(-1)))
        try store.save(way(id: "share:walkedXXXX", expires: now.addingTimeInterval(-1)))
        try store.link(walkUUID: UUID(), to: "share:walkedXXXX", arrival: nil)
        try Data("{\"half".utf8).write(to: dir.appendingPathComponent("index.json"))
        try Data("{\"half".utf8).write(to: dir.appendingPathComponent("links/\(UUID().uuidString).json"))
        store.sweepExpired(now: now)
        XCTAssertNil(store.load(id: "share:unwalkedXX"))
        XCTAssertNotNil(store.load(id: "share:walkedXXXX"))
    }

    func testADamagedOwnWayIsReplacedByTheNextWalk() throws {
        let way = ownWay(UUID(), voices: ["a"])
        try store.save(way)
        try Data("{\"half".utf8).write(to: dir.appendingPathComponent("\(way.id)/way.json"))
        try store.save(way)
        XCTAssertEqual(store.load(id: way.id), way)
    }

    // MARK: - Replies follow their voice

    private func ownWay(_ id: UUID, voices: [String]) -> Way {
        Way(id: "walk:\(id.uuidString)", source: .ownWalk(id), title: "own", departedAt: now, tzIdentifier: nil,
            expires: nil, route: [], totalDistanceMeters: 0, theirActiveSeconds: 0,
            moments: voices.enumerated().map { n, path in
                WayMoment(id: "voice-\(n + 1)", frac: Double(n) / 10, at: nil,
                          kind: .voice(endFrac: 1, duration: 5, kind: .spoken, media: .recording(relativePath: path)))
            }, weather: nil)
    }

    /// An own walk's voices are numbered by the recordings still on the phone,
    /// so deleting the first one gives every later voice a new number.
    func testRepliesFollowTheirVoiceWhenAnEarlierRecordingIsDeleted() throws {
        let walk = UUID(), before = ownWay(walk, voices: ["a", "b", "c"])
        for (n, path) in [(1, "a"), (2, "b"), (3, "c")] {
            try store.setReply(wayId: before.id, originN: n, relativePath: "reply-\(path)", originPath: path)
        }
        XCTAssertEqual(store.replies(for: ownWay(walk, voices: ["b", "c"])), [1: "reply-b", 2: "reply-c"])
        XCTAssertEqual(store.replies(for: before), [1: "reply-a", 2: "reply-b", 3: "reply-c"],
                       "a voice that comes back finds its reply")
    }

    /// Up to 2.2.0 every reply was filed by number, and only the Way saved
    /// beside them still knows which voice each number was.
    func testRepliesFiledByNumberFollowTheirVoiceToo() throws {
        let walk = UUID(), before = ownWay(walk, voices: ["a", "b", "c"])
        try store.save(before)
        for n in 1...3 { try store.setReply(wayId: before.id, originN: n, relativePath: "reply-\(n)") }
        let rebuilt = ownWay(walk, voices: ["b", "c"])
        XCTAssertEqual(store.replies(for: rebuilt), [1: "reply-2", 2: "reply-3"], "as the walk begins")

        try store.save(rebuilt)
        XCTAssertEqual(store.replies(for: rebuilt), [1: "reply-2", 2: "reply-3"], "after it ends")
        try store.save(rebuilt)
        XCTAssertEqual(store.replies(for: rebuilt), [1: "reply-2", 2: "reply-3"], "and after the next")
    }

    /// The phone can lose sight of recordings and find them again, and a walk
    /// taken in between must not cost the replies.
    func testRepliesOutliveAWalkTakenWhileTheRecordingsWereMissing() throws {
        let walk = UUID(), whole = ownWay(walk, voices: ["a", "b"])
        try store.save(whole)
        for n in 1...2 { try store.setReply(wayId: whole.id, originN: n, relativePath: "reply-\(n)") }
        try store.save(ownWay(walk, voices: []))
        try store.save(ownWay(walk, voices: ["b"]))
        XCTAssertEqual(store.replies(for: whole), [1: "reply-1", 2: "reply-2"])
    }

    /// Saving the new numbering over replies still filed by the old one would
    /// put each under another voice.
    func testAWayIsNotRenumberedWhileItsRepliesCannotBeRead() throws {
        let walk = UUID(), before = ownWay(walk, voices: ["a", "b"])
        try store.save(before)
        try store.setReply(wayId: before.id, originN: 2, relativePath: "reply-2")
        let rebuilt = ownWay(walk, voices: ["b"])
        try withUnreadable(dir.appendingPathComponent("\(before.id)/replies.json")) {
            XCTAssertThrowsError(try store.save(rebuilt))
        }
        try withUnreadable(dir.appendingPathComponent("\(before.id)/way.json")) {
            XCTAssertThrowsError(try store.save(rebuilt), "the only record of what the old numbers meant")
        }
        XCTAssertEqual(store.load(id: before.id), before)
        XCTAssertEqual(store.replies(for: rebuilt), [1: "reply-2"])
    }

    func testANewReplyReplacesTheOneFiledByNumber() throws {
        let walk = UUID(), way = ownWay(walk, voices: ["a"])
        try store.save(way)
        try store.setReply(wayId: way.id, originN: 1, relativePath: "old")
        try store.setReply(wayId: way.id, originN: 1, relativePath: "new", originPath: "a")
        XCTAssertEqual(store.replies(for: way), [1: "new"])
        try store.save(way)
        XCTAssertEqual(store.replies(for: way), [1: "new"])
    }

    private func withUnreadable(_ file: URL, _ body: () throws -> Void) throws {
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        try body()
    }
}
