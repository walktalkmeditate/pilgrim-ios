import AVFoundation
import XCTest
@testable import Pilgrim

final class InkSoundsTests: XCTestCase {
    private var utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// One walk in each moon of a year, with a good night of land between them.
    private func land(hour: Int, _ change: (inout EmakiWalk) -> Void = { _ in }) throws -> InkLand {
        let read = ISO8601DateFormatter()
        let walks = try ["2026-01-15", "2026-04-15", "2026-07-15", "2026-10-15"].map { day in
            EmakiWalks.walk(try XCTUnwrap(read.date(from: "\(day)T\(hour < 10 ? "0" : "")\(hour):00:00Z"))) { walk in change(&walk) }
        }
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: try XCTUnwrap(read.date(from: "2026-11-01T00:00:00Z"))))
    }

    /// Without the first, which is close to the fire of the house.
    private func sounds(_ land: InkLand) -> [InkSounds] { land.places.dropFirst().map { InkSounds.at($0.up, on: land, calendar: utc) } }

    func testEachPlaceHasTheSoundOfItsHourAndSeason() throws {
        XCTAssertEqual(try sounds(land(hour: 7)), [.birds, .birds, .forest])
        XCTAssertEqual(try sounds(land(hour: 21)), [.forest, .crickets, .forest])
        XCTAssertEqual(try sounds(land(hour: 12) { $0.line = EmakiWalks.loop }), [.stream, .stream, .stream])
        XCTAssertEqual(try sounds(land(hour: 7) { ($0.line, $0.condition) = (EmakiWalks.loop, .heavyRain) }), [.rain, .rain, .rain])
        XCTAssertEqual(try sounds(land(hour: 7) { ($0.isReleased, $0.condition) = (true, .heavyRain) }), [.forest, .forest, .forest])
    }

    func testAtTheHouseThereIsAFireAndOverTheMountainsTheForest() throws {
        let land = try land(hour: 12) { $0.line = EmakiWalks.loop }, door = try XCTUnwrap(land.door), moon = try XCTUnwrap(land.moons.first)
        XCTAssertEqual(InkSounds.at(door.up, on: land, calendar: utc), .fire)
        XCTAssertEqual(InkSounds.at(moon.top - 330, on: land, calendar: utc), .forest)
    }

    func testASoundIsGoneBeforeTheNextBegins() {
        var mixer = InkMixer()
        func pass(_ seconds: Double, isMoving: Bool = true, _ wanted: InkSounds) {
            for _ in 0..<Int(seconds * 10) {
                let before = mixer
                mixer.pass(0.1, isMoving: isMoving, wanted: wanted)
                if let old = before.current, let new = mixer.current, old != new { XCTAssertEqual(mixer.gain, 0) }
                XCTAssertLessThan(abs(mixer.loudness - before.loudness), 0.21, "never at once")
            }
        }
        pass(4, .stream)
        XCTAssertEqual(mixer.current, .stream)
        XCTAssertGreaterThan(mixer.loudness, 0.95)
        pass(0.4, .fire)
        XCTAssertEqual(mixer.gain, 1, "passed quickly it is not heard")
        pass(3, .fire)
        XCTAssertEqual(mixer.current, .fire)
        XCTAssertEqual(mixer.gain, 1, accuracy: 0.001)
        pass(2.5, isMoving: false, .fire)
        XCTAssertTrue(mixer.isOver, "two seconds after the land has come to rest")
    }

    func testADropIsAShortSoundThatEveryPhoneCanPlay() throws {
        for number in [0, 3, 12] {
            let samples = InkDrop.samples(number)
            XCTAssertEqual(Double(samples.count) / Double(InkDrop.rate), 0.9, accuracy: 0.01)
            XCTAssertLessThan(abs(Int(samples[0])), 50)
            XCTAssertLessThan(abs(Int(samples[samples.count - 1])), 50, "it does not click")
            XCTAssertEqual(try AVAudioPlayer(data: InkDrop.file(number)).duration, 0.9, accuracy: 0.02)
        }
    }
}
