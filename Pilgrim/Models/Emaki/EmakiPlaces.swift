/// Which walks were in the same place.
enum EmakiPlaces {
    /// A place number for each walk, or nil without a trail. Give walks in order of time: later ones never change the
    /// numbers of earlier ones.
    static func numbered(_ walks: [EmakiWalk]) -> [Int?] {
        var places: [[EmakiTrail]] = []
        return walks.map { walk in
            guard let trail = walk.line?.trail else { return nil }
            let shares = places.map { place in place.map { trail.shared(with: $0) }.max() ?? 0 }
            if let best = shares.indices.max(by: { shares[$0] < shares[$1] }), shares[best] >= 0.6 {
                // The first walks describe a place well enough, and comparing with hundreds would be slow.
                if places[best].count < 6 { places[best].append(trail) }
                return best
            }
            places.append([trail])
            return places.count - 1
        }
    }
}
