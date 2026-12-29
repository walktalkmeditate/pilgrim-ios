import AVFoundation
import XCTest
@testable import Pilgrim

@MainActor
final class InkVoicesTests: XCTestCase {
    private var made: [URL] = []

    override func tearDown() async throws { made.forEach { try? FileManager.default.removeItem(at: $0) } }

    /// A moment of silence in the folder where recordings are.
    private func recording(seconds: Double) throws -> String {
        let name = "ink-voice-\(UUID().uuidString).wav", folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = folder.appending(path: name), format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 8000)))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        made.append(url)
        return name
    }

    private func wait(_ until: () -> Bool) async throws {
        for _ in 0..<400 where !until() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(until())
    }

    func testOneFollowsTheOtherAndThenItIsQuiet() async throws {
        let voices = InkVoices([(try recording(seconds: 0.2), 0.2, nil), ("gone.wav", 5, nil), (try recording(seconds: 0.2), 0.2, " Hello ")])
        XCTAssertEqual(voices.words, "Hello")
        voices.toggle()
        XCTAssertTrue(voices.isPlaying)
        try await wait { !voices.isPlaying }
        voices.toggle()
        XCTAssertTrue(voices.isPlaying, "and it can be heard again")
        voices.stop()
        XCTAssertFalse(voices.isPlaying)
    }

    func testAPauseGoesOnWhereItWas() async throws {
        let voices = InkVoices([(try recording(seconds: 3), 3, nil)])
        voices.toggle()
        voices.toggle()
        XCTAssertFalse(voices.isPlaying)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(voices.isPlaying)
        voices.toggle()
        XCTAssertTrue(voices.isPlaying)
        voices.stop()
    }

    func testWithNothingToHear() {
        XCTAssertTrue(InkVoices([]).isEmpty)
        let gone = InkVoices([("gone.wav", 5, "Hello")])
        XCTAssertTrue(gone.isEmpty, "a file that was deleted cannot be offered")
        XCTAssertEqual(gone.minutes, 0)
        XCTAssertEqual(gone.words, "Hello", "but what was written down stays")
        gone.toggle()
        XCTAssertFalse(gone.isPlaying)
    }

    func testItHearsWhatIsNew() throws {
        let voices = InkVoices([(try recording(seconds: 1), 1, nil)])
        XCTAssertNil(voices.words)
        voices.read([(try recording(seconds: 1), 1, "Written down since"), (try recording(seconds: 1), 1, nil)])
        XCTAssertEqual(voices.words, "Written down since")
        XCTAssertEqual(voices.minutes, 2)
    }

    func testLongWordsAreCutBetweenWords() {
        let long = String(repeating: "walking ", count: 40), beginning = InkVoices.beginning(of: long)
        XCTAssertTrue(beginning.hasSuffix("walking…"))
        XCTAssertLessThan(beginning.count, 162)
        XCTAssertEqual(InkVoices.beginning(of: "Short."), "Short.")
    }
}
