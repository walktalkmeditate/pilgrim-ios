import CoreGraphics
import Foundation
import Observation

/// The pictures of the years. Each is painted when it is looked at.
@MainActor @Observable
final class InkYears {
    private(set) var all: [Int] = []
    private(set) var years: [Int: InkYear] = [:]
    private(set) var pictures: [Int: CGImage] = [:]
    /// The others are still being painted, from the first moon up.
    private(set) var finished: Set<Int> = []
    @ObservationIgnored private let journal: InkJournal
    @ObservationIgnored private let studio: EmakiStudio

    @ObservationIgnored private var edition: Int?

    init(journal: InkJournal, studio: EmakiStudio = .shared) {
        (self.journal, self.studio) = (journal, studio)
        renew()
    }

    /// Goes up when the walks were read again because one is gone.
    var reading: Int {
        // The roll says nothing when it changes, but the land comes with it.
        _ = journal.land
        return journal.roll?.edition ?? 0
    }

    private func renew() {
        guard edition != reading else { return }
        edition = reading
        all = (journal.roll?.book).map { InkYear.years(in: $0) } ?? []
        (years, pictures, finished) = ([:], [:], [])
    }

    func look(at number: Int, on paper: InkPaper) async {
        renew()
        guard !finished.contains(number), let roll = journal.roll else { return }
        let colors = journal.colors
        let year = await Task.detached(priority: .userInitiated) { InkYear(number, in: roll, colors: colors) }.value
        guard let year, !Task.isCancelled else { return }
        years[number] = year
        // They are large, and nobody sees more than one and its neighbors.
        pictures = pictures.filter { abs($0.key - number) <= 1 }
        finished = finished.filter { abs($0 - number) <= 1 }
        var pages: [CGImage] = []
        for page in year.pages(on: paper) {
            guard let image = await studio.passingImage(of: page, edition: roll.edition), !Task.isCancelled else { return }
            pages.append(image)
            let soFar = pages, height = year.height
            guard let picture = await Task.detached(operation: { InkYear.joined(soFar, height: height, paper: paper) }).value, !Task.isCancelled else { return }
            pictures[number] = picture
        }
        finished.insert(number)
    }

    /// The walker for the film, painted when somebody first wants to see one.
    @ObservationIgnored private var figures: [InkPaper: [CGImage]] = [:]

    func film(of number: Int, on paper: InkPaper, words: String?) async -> InkFilmPainter? {
        guard finished.contains(number), let year = years[number], let picture = pictures[number] else { return nil }
        if figures[paper] == nil {
            guard let walker = await studio.walker(on: paper, isNight: false), let greeting = await studio.greeting(on: paper, isNight: false) else { return nil }
            figures[paper] = walker + greeting
        }
        return InkFilmPainter(film: InkFilm(year), picture: picture, figures: figures[paper] ?? [], paper: paper, title: String(number), words: words)
    }

    /// Nil when it was cancelled, or a walk has gone in the meantime.
    func file(of painter: InkFilmPainter, named name: String, onPart: @escaping @Sendable (Double) -> Void) async -> URL? {
        guard let edition = journal.roll?.edition else { return nil }
        let passing = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
        do {
            try await InkFilmWriter.write(painter, to: passing, onPart: onPart)
        } catch {
            return nil
        }
        return studio.shelf.share(film: passing, named: name, edition: edition)
    }

    /// Written where archiving a walk also deletes it. The words are the walker's to add.
    func file(of number: Int, on paper: InkPaper, words: (title: String, line: String)?) async -> URL? {
        guard finished.contains(number), let picture = pictures[number], let roll = journal.roll else { return nil }
        let shelf = studio.shelf
        return await Task.detached(priority: .userInitiated) {
            InkYearPrint.image(of: picture, on: paper, words: words).pngData().flatMap { shelf.share($0, named: "Pilgrim \(number)", edition: roll.edition) }
        }.value
    }
}
