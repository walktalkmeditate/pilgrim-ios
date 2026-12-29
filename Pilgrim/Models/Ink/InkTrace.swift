import Foundation

/// What a walk left on the land beside its water. At most one thing, and never by chance.
struct InkTrace: Codable, Equatable, Sendable {
    /// In the order in which they win.
    enum Kind: String, Codable, CaseIterable, Sendable {
        case stoneGate, redGate, cairn, staffs, teahouse, redTree, goldenTree, pines, paper, flowers, stones, lantern
    }

    var kind: Kind
    /// Stones, for a cairn and for standing stones.
    var amount = 0
    /// Two colors of a photo, for its flowers.
    var colors: [[Double]] = []
}

enum InkTraces {
    /// `shared` are the walks with a page that can still be opened. `colors` gives two colors for each photo that is still there.
    static func all(in book: EmakiBook, shared: Set<UUID>, colors: [String: [[Double]]]) -> [UUID: InkTrace] {
        var traces: [UUID: InkTrace] = [:], found = 0, honored = 0
        // The very first walk is not a long one yet.
        let longest = book.walks.count < 3 ? nil : book.walks.filter { !$0.isReleased && $0.km > 0 }.max { $0.km < $1.km }?.id
        for (index, walk) in book.walks.enumerated() where !walk.isReleased {
            let arrivals = walk.honorArrival ? 1 : 0
            let isThreshold = !GoshuinMilestones.seekingMilestones(arrivalsInWalk: walk.seekArrivals, arrivalsBefore: found).isEmpty
                || !GoshuinMilestones.honorMilestones(arrivalsInWalk: arrivals, arrivalsBefore: honored).isEmpty
            found += walk.seekArrivals
            honored += arrivals
            let flowers = walk.photos.lazy.compactMap { colors[$0] }.first { !$0.isEmpty }
            traces[walk.id] = if isThreshold {
                InkTrace(kind: .stoneGate)
            } else if index == 0 || (index + 1).isMultiple(of: 10) {
                InkTrace(kind: .redGate)
            } else if walk.seekArrivals > 0 {
                InkTrace(kind: .cairn, amount: min(2 + walk.seekArrivals, 5))
            } else if walk.honorArrival {
                InkTrace(kind: .staffs)
            } else if walk.id == longest {
                InkTrace(kind: .teahouse)
            } else if let mark = walk.mark {
                InkTrace(kind: mark == .transformative ? .redTree : (mark == .peaceful ? .pines : .goldenTree))
            } else if shared.contains(walk.id) {
                InkTrace(kind: .paper)
            } else if let flowers {
                InkTrace(kind: .flowers, colors: flowers)
            } else if walk.waypoints > 0 {
                InkTrace(kind: .stones, amount: min(walk.waypoints, 7))
            } else if book.isDark(index) {
                InkTrace(kind: .lantern)
            } else {
                nil
            }
        }
        return traces
    }
}

/// How a walk feels under the thumb as it goes by.
enum InkTouch {
    case plain, long, gate, cairn

    init(_ place: InkLand.Place) {
        self = switch place.trace?.kind {
        case .redGate, .stoneGate: .gate
        case .cairn, .staffs: .cairn
        default: place.walk.end.timeIntervalSince(place.walk.start) > 3600 ? .long : .plain
        }
    }
}
