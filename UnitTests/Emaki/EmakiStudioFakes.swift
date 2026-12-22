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
    var whileReading: @Sendable () -> Void = {}
    var whilePainting: @Sendable () -> Void = {}
    private(set) var readings = 0
    private(set) var painted: [EmakiComposition] = []
    private(set) var known: [Int] = []

    func studio() -> EmakiStudio {
        EmakiStudio(shelf: shelf, sources: .init(
            walks: { [self] _, before in
                readings += 1
                known.append(before.count)
                let read = walks
                whileReading()
                return read
            },
            archived: { [self] in archived },
            wishes: { [self] in wishes },
            hasPhoto: { [self] in photos[$0] != nil },
            colors: { [self] in photos[$0] == true ? [[200, 80, 90], [250, 220, 60]] : nil },
            paint: { [self] composition in
                painted.append(composition)
                whilePainting()
                return EmakiWork.isWanted() ? EmakiSample.painting() : nil
            }))
    }
}
