import XCTest
@testable import Pilgrim

final class InkAskingTests: XCTestCase {
    private func land(_ count: Int, _ change: (inout EmakiWalk, Int) -> Void = { _, _ in }) -> InkLand {
        let moons = max(1, (count + 27) / 28)
        let walks = (0..<moons).flatMap { moon in
            EmakiWalks.moon(330 - moon, count: min(28, count - moon * 28)) { walk, index in change(&walk, index) }
        }
        return InkLand(EmakiBook(walks, ledger: EmakiLedger(), wishes: EmakiWishes(), now: EmakiWalks.day(28, of: 330)))
    }

    private func word(_ light: InkAsking.Light) -> String { String(light.sentence[light.word]) }

    func testAWordIsFoundInWhatWasMeantAndInWhatWasSaid() {
        let land = land(5) { walk, index in walk.intention = index == 1 ? "for Mother" : nil }, ids = land.places.map(\.walk.id)
        let asking = InkAsking(land, said: [ids[3]: ["It rained.", "My mother laughed! Then we went on."], ids[4]: ["Nothing."]])
        let lights = asking.lights(for: " MOTHER ")
        XCTAssertEqual(lights.map(\.place.walk.id), [ids[1], ids[3]])
        XCTAssertEqual(lights.map(\.sentence), ["for Mother", "My mother laughed!"], "only the sentence with the word")
        XCTAssertEqual(lights.map(word), ["Mother", "mother"])
        XCTAssertTrue(asking.lights(for: "father").isEmpty)
        XCTAssertTrue(asking.lights(for: "m").isEmpty, "one letter is no word")
        XCTAssertTrue(asking.lights(for: "  ").isEmpty)
    }

    func testAccentsDoNotMatterAndOtherWritingDoesNotEither() {
        let land = land(4), ids = land.places.map(\.walk.id)
        let asking = InkAsking(land, said: [ids[0]: ["Un café à Vézelay."], ids[1]: ["山の上で母を思った。静かだった。"], ids[2]: ["Straße nach Süden 🌲 und zurück"]])
        XCTAssertEqual(asking.lights(for: "cafe").map(word), ["café"])
        XCTAssertEqual(asking.lights(for: "VEZELAY").map(\.sentence), ["Un café à Vézelay."])
        XCTAssertEqual(asking.lights(for: "母").map(\.sentence), ["山の上で母を思った。"], "where one sign is a word it is enough")
        XCTAssertEqual(asking.lights(for: "suden").map(word), ["Süden"])
    }

    func testAnArchivedWalkHasNoWords() {
        let land = land(2) { walk, _ in (walk.intention, walk.isReleased) = ("the sea", true) }
        XCTAssertTrue(InkAsking(land, said: Dictionary(uniqueKeysWithValues: land.places.map { ($0.walk.id, ["the sea"]) })).lights(for: "sea").isEmpty)
    }

    func testALongSentenceIsCutBetweenWords() throws {
        let long = "And then I walked on and on and on through the wet grass until the river came into view and everything smelled of mint and rain and I thought of nothing at all for once"
        let range = try XCTUnwrap(long.range(of: "river")), (sentence, word) = InkAsking.sentence(around: range, in: long)
        XCTAssertLessThan(sentence.count, 118)
        XCTAssertEqual(String(sentence[word]), "river")
        XCTAssertTrue(sentence.hasPrefix("…") && sentence.hasSuffix("…"))
        for part in sentence.trimmingCharacters(in: ["…"]).split(separator: " ") { XCTAssertTrue(long.split(separator: " ").contains(part), "\(part) is a whole word") }
    }

    func testOnlyWordsThatTheLandKnowsTwiceAreOffered() {
        let land = land(5), ids = land.places.map(\.walk.id)
        let asking = InkAsking(land, said: [ids[0]: ["the river"], ids[1]: ["a river and rain"], ids[2]: ["rain"], ids[3]: ["River, rain"], ids[4]: ["dust"]])
        XCTAssertEqual(asking.suggestions(from: ["dust", "rain", "river", "Rain", "snow"]), ["rain", "river"])
    }

    /// Typing must not wait for it.
    func testFiveHundredWalksAnswerAtOnce() {
        let land = land(500), text = String(repeating: "We walked along the water and said little. ", count: 60)
        let asking = InkAsking(land, said: Dictionary(uniqueKeysWithValues: land.places.map { ($0.walk.id, [text, "At last the heron."]) }))
        let start = Date()
        XCTAssertEqual(asking.lights(for: "heron").count, 500)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
    }
}
