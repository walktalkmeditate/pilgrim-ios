import AVFoundation
import XCTest
@testable import Pilgrim

final class InkFilmTests: XCTestCase {
    private func year(_ moons: Int) -> InkYear {
        InkYear(year: 2026, moons: (0..<moons).map {
            .init(index: 320 + $0, dayOfYear: Double($0) * 29 + 14, rule: nil, water: nil, trace: nil, walks: 2, talkMinutes: 0)
        }, sunElevation: 10, walkCount: moons * 2, km: 40)
    }

    func testAWholeYearTakesHalfAMinuteAndAShortOneIsShorter() {
        XCTAssertEqual(InkFilm(year(13)).seconds, 31, accuracy: 1)
        XCTAssertEqual(InkFilm(year(6)).seconds, 17.5)
        XCTAssertEqual(InkFilm(year(1)).seconds, 12)
    }

    func testTheWalkerIsAlwaysInThePictureAndNeverJumps() {
        for moons in [1, 2, 3, 13] {
            let film = InkFilm(year(moons))
            var before = film.at(0)
            XCTAssertEqual(before.up, film.from)
            for frame in 1...Int(film.seconds * 30) {
                let now = film.at(Double(frame) / 30)
                XCTAssertGreaterThanOrEqual(now.bottom, 0)
                XCTAssertLessThanOrEqual(now.bottom + now.height, film.height + 0.001)
                XCTAssertGreaterThanOrEqual(now.left, 0)
                XCTAssertLessThanOrEqual(now.left + now.width, 1000.001)
                XCTAssertTrue((now.left + 40...now.left + now.width - 40).contains(now.x), "\(moons) moons, frame \(frame)")
                XCTAssertTrue((now.bottom + 40...now.bottom + now.height - 200).contains(now.up))
                XCTAssertGreaterThanOrEqual(now.up, before.up)
                XCTAssertLessThan(now.up - before.up, 9)
                XCTAssertLessThan(abs(now.bottom - before.bottom), 9)
                before = now
            }
            XCTAssertEqual(before.up, film.to, accuracy: 0.001)
            XCTAssertEqual(before.figure, InkWalker.steps + InkWalker.seats + InkWalker.greetings, "at the end they tip their hat")
            XCTAssertEqual(before.closing, 1)
        }
    }

    func testTheYearIsThereAtBothEndsAndNotOnTheWay() {
        let film = InkFilm(year(13))
        XCTAssertEqual(film.at(0).opening, 1, "the first picture stands for the film")
        XCTAssertEqual(film.at(1.5).closing, 0, "what it came to is told at the end")
        XCTAssertEqual(film.at(12).opening + film.at(12).closing, 0)
        XCTAssertGreaterThan(film.at(film.seconds).closing, 0.99)
        XCTAssertLessThan(film.at(4).day, film.at(20).day)
    }

    func testTheWindowIsLitAroundTheTurnOfTheYear() throws {
        let read = ISO8601DateFormatter()
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        for (day, isLit) in [("2026-12-20", false), ("2026-12-21", true), ("2027-01-06", true), ("2027-01-07", false), ("2026-06-21", false)] {
            XCTAssertEqual(InkFilm.isSeason(try XCTUnwrap(read.date(from: day + "T12:00:00Z")), calendar: utc), isLit, day)
        }
    }

    private func painter(_ year: InkYear, words: String? = nil) throws -> InkFilmPainter {
        let picture = try XCTUnwrap(InkYear.joined([], height: year.height)), stand = try XCTUnwrap(InkYear.joined([], height: 20))
        return InkFilmPainter(film: InkFilm(year), picture: picture, figures: Array(repeating: stand, count: 17), paper: .light, title: "2026", words: words)
    }

    func testTheFileIsAsLongAndAsLargeAsItShouldBe() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "a.mp4")
        try await InkFilmWriter.write(painter(year(1), words: "2 walks"), to: file, seconds: 1.5)
        let asset = AVURLAsset(url: file), length = try await asset.load(.duration), track = try await asset.loadTracks(withMediaType: .video)[0]
        let size = try await track.load(.naturalSize), sounds = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(length.seconds, 1.5, accuracy: 0.05)
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        XCTAssertTrue(sounds.isEmpty)
    }

    func testAFilmThatNobodyWaitsForLeavesNoFile() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).mp4"), painter = try painter(year(13))
        let work = Task { try await InkFilmWriter.write(painter, to: file) }
        try await Task.sleep(for: .milliseconds(200))
        work.cancel()
        _ = await work.result
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
