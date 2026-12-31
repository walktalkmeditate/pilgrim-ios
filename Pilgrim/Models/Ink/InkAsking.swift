import Foundation

/// Looks for a word in everything that was written or said on the walks. All of it stays in memory, and only for as long as
/// it is dusk.
struct InkAsking: Sendable {
    struct Light: Equatable, Sendable {
        let place: InkLand.Place
        /// The sentence with the word in it, and where the word is.
        let sentence: String
        let word: Range<String.Index>
    }

    private struct Leaf: Sendable { let place: InkLand.Place, texts: [(text: String, plain: String)] }
    private let leaves: [Leaf]

    /// `said` is what was written down of each walk's recordings, in the order they were made.
    init(_ land: InkLand, said: [UUID: [String]]) {
        leaves = land.places.compactMap { place in
            guard !place.walk.isReleased else { return nil }
            let texts = ([place.walk.intention].compactMap(\.self) + (said[place.walk.id] ?? [])).filter { !$0.isEmpty }
            return texts.isEmpty ? nil : Leaf(place: place, texts: texts.map { ($0, Self.plain($0)) })
        }
    }

    /// Capitals and accents do not matter.
    private static let alike: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
    private static func plain(_ text: String) -> String { text.folding(options: alike, locale: nil) }

    /// One letter is a word only where words are written with one.
    static func isEnough(_ word: String) -> Bool {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        return word.count > 1 || word.unicodeScalars.contains { $0.value > 0x2E7F }
    }

    /// Oldest first, as the walks are.
    func lights(for word: String) -> [Light] {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines), wanted = Self.plain(word)
        guard Self.isEnough(word), !wanted.isEmpty else { return [] }
        return leaves.compactMap { leaf in
            for (text, plain) in leaf.texts where plain.contains(wanted) {
                guard let range = text.range(of: word, options: Self.alike) else { continue }
                let (sentence, place) = Self.sentence(around: range, in: text)
                return Light(place: leaf.place, sentence: sentence, word: place)
            }
            return nil
        }
    }

    /// Enough around the word to remember it by, and never half a word.
    static func sentence(around word: Range<String.Index>, in text: String, most: Int = 110) -> (String, Range<String.Index>) {
        let ends: Set<Character> = [".", "!", "?", "…", "\n", "。", "！", "？"]
        let first = text[..<word.lowerBound].lastIndex(where: ends.contains).map(text.index(after:)) ?? text.startIndex
        let last = text[word.upperBound...].firstIndex(where: ends.contains).map { text[$0] == "\n" ? $0 : text.index(after: $0) } ?? text.endIndex
        var from = first, to = last, isCutBefore = false, isCutAfter = false
        let room = max(12, (most - text.distance(from: word.lowerBound, to: word.upperBound)) / 2)
        if text.distance(from: from, to: word.lowerBound) > room {
            let near = text.index(word.lowerBound, offsetBy: -room)
            from = text[near..<word.lowerBound].firstIndex { $0.isWhitespace } ?? near
            isCutBefore = true
        }
        if text.distance(from: word.upperBound, to: to) > room {
            let near = text.index(word.upperBound, offsetBy: room)
            to = text[word.upperBound..<near].lastIndex { $0.isWhitespace } ?? near
            isCutAfter = true
        }
        while from < word.lowerBound, text[from].isWhitespace { from = text.index(after: from) }
        while to > word.upperBound, text[text.index(before: to)].isWhitespace { to = text.index(before: to) }
        let before = (isCutBefore ? "…" : "") + text[from..<word.lowerBound], found = String(text[word])
        let whole = before + found + text[word.upperBound..<to] + (isCutAfter ? "…" : "")
        let start = whole.index(whole.startIndex, offsetBy: before.count)
        return (whole, start..<whole.index(start, offsetBy: found.count))
    }

    /// Words that come back, of which the land knows at least two walks. The most frequent first.
    func suggestions(from words: [String], most: Int = 3) -> [String] {
        var seen: Set<String> = []
        return words.filter { seen.insert(Self.plain($0)).inserted }
            .map { ($0, lights(for: $0).count) }.filter { $0.1 > 1 }
            .sorted { $0.1 > $1.1 }.prefix(most).map(\.0)
    }
}
