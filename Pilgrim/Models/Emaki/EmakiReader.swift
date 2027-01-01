import CoreStore
import Foundation

/// Brings walks out of the database as plain values.
enum EmakiReader {
    /// Reads one route at a time and lets go of the database in between, so that saving a walk never waits for all of them.
    /// `known` are walks read before, whose routes need not be read again. `keep` gets each of the others as soon as it is
    /// whole, so that a reading that is stopped was not for nothing.
    static func walks(in stack: DataStack, archived: Set<String>, known: [UUID: EmakiWalk] = [:], keep: EmakiStudio.Sources.Keep = { _ in }) async throws -> [EmakiWalk] {
        var walks = try await read(stack) { transaction in
            try transaction.fetchAll(From<Walk>().orderBy(.ascending(\._startDate))).compactMap { summary(of: $0, archived: archived) }
        }
        for index in walks.indices where !walks[index].isReleased {
            try EmakiWork.check()
            if let before = known[walks[index].id], !before.isReleased, before.start == walks[index].start, before.end == walks[index].end {
                (walks[index].latitude, walks[index].longitude, walks[index].line) = (before.latitude, before.longitude, before.line)
                continue
            }
            let id = walks[index].id, fixes = try await read(stack) { try route(of: id, in: $0) }
            walks[index].latitude = fixes.first?.latitude
            walks[index].longitude = fixes.first?.longitude
            walks[index].line = EmakiLine(fixes)
            keep(walks[index])
        }
        return walks
    }

    private static func read<Result>(
        _ stack: DataStack, _ body: @escaping (AsynchronousDataTransaction) throws -> Result
    ) async throws -> Result {
        try await withCheckedThrowingContinuation { continuation in
            stack.perform(asynchronous: body) { result in
                switch result {
                case .success(let value): continuation.resume(returning: value)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func summary(of walk: Walk, archived: Set<String>) -> EmakiWalk? {
        guard let id = walk._uuid.value else { return nil }
        var result = EmakiWalk(id: id, start: walk._startDate.value, end: walk._endDate.value)
        result.isReleased = archived.contains(id.uuidString)
        result.km = sane(walk._distance.value / 1000)
        result.sitMinutes = sane(walk._meditateDuration.value / 60)
        result.talkMinutes = sane(walk._talkDuration.value / 60)
        if result.isReleased { return result }
        result.intention = walk._comment.value.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
        result.climb = sane(walk._ascend.value)
        result.condition = walk._weatherCondition.value.flatMap(WeatherCondition.init)
        result.temperature = walk._weatherTemperature.value
        result.humidity = walk._weatherHumidity.value
        result.windSpeed = walk._weatherWindSpeed.value
        result.mark = walk._favicon.value.flatMap(WalkFavicon.init).map { favicon in
            switch favicon {
            case .flame: .transformative
            case .leaf: .peaceful
            case .star: .extraordinary
            }
        }
        let events = walk._workoutEvents.value.map { $0._eventType.value }
        result.seekArrivals = events.count { $0 == .seekArrival }
        result.isHonor = events.contains(.honorMode)
        result.honorArrival = events.contains(.honorArrival)
        result.waypoints = walk._waypoints.value.count
        result.photos = walk._walkPhotos.value.sorted { $0._capturedAt.value < $1._capturedAt.value }.map { $0._localIdentifier.value }
        return result
    }

    /// An imported file may hold anything, and one absurd number must not cost a whole moon its painting.
    private static func sane(_ value: Double) -> Double { value.isFinite ? min(max(value, 0), 100_000) : 0 }

    /// Four columns as plain rows. Loading every sample as an object takes many times longer.
    private static func route(of id: UUID, in transaction: AsynchronousDataTransaction) throws -> [EmakiFix] {
        guard let walk = try transaction.fetchOne(From<Walk>().where(\._uuid == id)) else { return [] }
        return try transaction.queryAttributes(
            From<RouteDataSample>()
                .select(
                    NSDictionary.self, .attribute(\._timestamp), .attribute(\._latitude), .attribute(\._longitude), .attribute(\._altitude))
                .where(\._workout == walk)
                .orderBy(.ascending(\._timestamp))
        ).compactMap { row in
            guard let time = row["timestamp"] as? Date, let latitude = row["latitude"] as? Double,
                  let longitude = row["longitude"] as? Double, let altitude = row["altitude"] as? Double else { return nil }
            let fix = EmakiFix(latitude: latitude, longitude: longitude, altitude: altitude, time: time)
            return fix.isReal ? fix : nil
        }
    }
}
