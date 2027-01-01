import Foundation
@testable import Pilgrim

/// A studio with made-up walks, and a painter that takes no time.
final class EmakiStudioFakes: @unchecked Sendable {
    let files = EmakiSampleShelf()
    var shelf: EmakiShelf { files.shelf }
    var walks: [EmakiWalk] = []
    var archived: Set<String> = []
    var wishes = EmakiWishes()
    /// Photos in the library, and whether their pixels are on the phone.
    var photos: [String: Bool] = [:]
    var seesPhotos = true
    /// The reading stops once it has read this many.
    var interruption: Int?
    var whileReading: @Sendable () -> Void = {}
    /// How long each reading takes, by its number. The database lets another begin in the meantime.
    var readingTimes: [Int: Duration] = [:]
    var whilePainting: @Sendable () -> Void = {}
    private(set) var readings = 0
    private(set) var painted: [EmakiComposition] = []
    private(set) var pages: [Int] = []
    /// Windows of Path, in the order they were painted.
    private(set) var windows: [(today: InkToday, window: Int)] = []
    /// Single walks, and whether they were painted without what they brought.
    private(set) var scenes: [Bool] = []
    private(set) var sittings: [InkSitting] = []
    private(set) var homes: [InkHomeScene] = []
    var fails = false
    /// How long one of those takes, on the studio's own thread.
    var sittingTime = 0.0
    private(set) var known: [Int] = []

    func studio() -> EmakiStudio {
        EmakiStudio(shelf: shelf, sources: .init(
            walks: { [self] _, before, keep in
                readings += 1
                known.append(before.count)
                let read = walks, time = readingTimes[readings]
                if let time { try await Task.sleep(for: time) }
                whileReading()
                read.prefix(interruption ?? 0).forEach(keep)
                if interruption != nil { throw CancellationError() }
                return read
            },
            archived: { [self] in archived },
            wishes: { [self] in wishes },
            presence: { [self] in seesPhotos ? (photos[$0] == nil ? .deleted : .here) : .hidden },
            colors: { [self] in photos[$0] == true ? [[200, 80, 90], [250, 220, 60]] : nil },
            here: { [self] in seesPhotos ? $0.filter { photos[$0] != nil } : [] },
            paint: { [self] composition in
                painted.append(composition)
                whilePainting()
                return EmakiWork.isWanted() ? EmakiSample.painting() : nil
            },
            paintPage: { [self] page in
                pages.append(page.number)
                whilePainting()
                return EmakiWork.isWanted() ? EmakiSample.painting().image : nil
            },
            paintScene: { [self] _, isBare in
                scenes.append(isBare)
                return EmakiWork.isWanted() ? EmakiSample.painting().image : nil
            },
            paintToday: { [self] today, window in
                windows.append((today, window))
                whilePainting()
                return EmakiWork.isWanted() ? EmakiSample.painting().image : nil
            },
            paintSitting: { [self] sitting in
                sittings.append(sitting)
                Thread.sleep(forTimeInterval: sittingTime)
                return EmakiWork.isWanted() && !fails ? EmakiSample.painting().image : nil
            },
            paintHome: { [self] home in
                homes.append(home)
                return EmakiWork.isWanted() && !fails ? EmakiSample.painting().image : nil
            }))
    }
}
