import Foundation
import AVFoundation
import CoreStore

/// Crash recovery: decodes the checkpoint a SIGKILL'd walk left behind,
/// reconnects orphaned audio, and saves the walk back into the store.
extension WalkSessionGuard {

    /// The `WalkCheckpoint.schemaVersion` values this build can decode and
    /// recover. Tracks the writer's own bounds directly — bumping
    /// `WalkCheckpoint.currentSchemaVersion` automatically narrows the set of
    /// checkpoints older builds will accept, and raising the minimum is how a
    /// version that can no longer be read is retired.
    private static var supportedSchemaVersions: ClosedRange<Int> {
        WalkCheckpoint.minimumRecoverableSchemaVersion...WalkCheckpoint.currentSchemaVersion
    }

    /// Replaces a recording's file path with `""` (metadata-only) when the
    /// underlying `.m4a` is unplayable — the canonical signature of an
    /// AVAudioRecorder that was SIGKILL'd before `stop()` wrote its moov atom.
    /// Duration is preserved so the Talk timer still reads correctly after
    /// recovery; the walk summary row will show "Recording unavailable" and
    /// suppress playback controls.
    ///
    /// Parameters:
    /// - recording: the provisional recording from the checkpoint
    /// - fileURL: absolute URL of the on-disk file. Pass `nil` to skip the
    ///   disk check entirely (used in tests with the `durationProbe` param).
    /// - durationProbe: returns the playable duration for a file. In
    ///   production, defaults to `AVAudioFile` frame-count seconds.
    ///   Override in tests to avoid AVFoundation dependencies.
    static func sanitizeRecording(
        _ recording: TempVoiceRecording,
        fileURL: URL?,
        durationProbe: (URL) -> Double = WalkSessionGuard.defaultDurationProbe
    ) -> TempVoiceRecording {
        guard let fileURL else { return recording }

        let playableSeconds = durationProbe(fileURL)
        guard playableSeconds <= 0 else {
            return recording
        }

        try? FileManager.default.removeItem(at: fileURL)

        return TempVoiceRecording(
            uuid: recording.uuid,
            startDate: recording.startDate,
            endDate: recording.endDate,
            duration: recording.duration,
            fileRelativePath: "",
            transcription: nil,
            wordsPerMinute: nil,
            isEnhanced: false
        )
    }

    /// Playable duration in seconds from the decoded audio frames. A file an
    /// AVAudioRecorder was SIGKILL'd before closing has no readable moov atom,
    /// so `AVAudioFile(forReading:)` throws and we return 0 — the signal
    /// `sanitizeRecording` and the orphan scan both treat as "unplayable".
    static func defaultDurationProbe(_ url: URL) -> Double {
        guard let file = try? AVAudioFile(forReading: url) else { return 0 }
        let sampleRate = file.processingFormat.sampleRate
        guard sampleRate > 0 else { return 0 }
        return Double(file.length) / sampleRate
    }

    /// `sweepGate` is resolved on every path that leaves no checkpoint
    /// blocking the orphan sweep (no file, file deleted, or recovery
    /// committed). It is deliberately NOT resolved when the recovery save
    /// fails and the checkpoint is kept — sweeping then would delete the
    /// crashed walk's audio files before their DB rows exist (AF2).
    static func recoverIfNeeded(
        sweepGate: OrphanSweepGate = .shared,
        wayStore: WayStore = .shared,
        completion: @escaping (Date?) -> Void
    ) {
        guard DataManager.dataStack != nil else {
            print("\(tag) RECOVERY SKIPPED — DataManager not ready")
            completion(nil)
            return
        }

        let url = checkpointFileURL()

        guard FileManager.default.fileExists(atPath: url.path) else {
            print("\(tag) RECOVERY — no checkpoint file found")
            sweepGate.noteWalkRecoveryResolved()
            completion(nil)
            return
        }

        print("\(tag) RECOVERY — checkpoint file found, decoding...")

        guard let checkpoint = decodeRecoverableCheckpoint(at: url) else {
            sweepGate.noteWalkRecoveryResolved()
            completion(nil)
            return
        }

        let walk = checkpoint.walk
        let recordingDirUUID = extractRecordingDirectoryUUID(from: walk) ?? checkpoint.walkUUID
        reconnectOrphanedRecordings(walk: walk, walkUUID: recordingDirUUID)

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let sanitized = walk._voiceRecordings.map { recording -> TempVoiceRecording in
            guard isProvisional(recording), !recording.fileRelativePath.isEmpty else {
                return recording
            }
            let url = docs.appendingPathComponent(recording.fileRelativePath)
            return sanitizeRecording(recording, fileURL: url)
        }
        walk.replaceVoiceRecordings(sanitized)

        print("\(tag) RECOVERY — saving walk: start=\(walk.startDate), end=\(walk.endDate), routes=\(walk.routeData.count), pauses=\(walk.pauses.count), recordings=\(walk.voiceRecordings.count), intervals=\(walk.activityIntervals.count), waypoints=\(walk.waypoints.count)")

        let recovered = makeRecoveredWalk(from: checkpoint)

        DataManager.saveWalk(object: recovered) { success, error, saved in
            if success {
                // Linked first: until the link is written the checkpoint is
                // all that keeps an expired Way from the launch sweep.
                rebindWay(checkpoint: checkpoint, walkUUID: saved?.uuid, store: wayStore)
                try? FileManager.default.removeItem(at: url)
                print("\(tag) RECOVERY SUCCESS — walk from \(walk.startDate) saved, checkpoint deleted")
                sweepGate.noteWalkRecoveryResolved()
                completion(walk.startDate)
            } else {
                print("\(tag) RECOVERY SAVE FAILED: \(String(describing: error)), keeping checkpoint for retry")
                completion(nil)
            }
        }
    }

    /// Everything the walk-end save does for an honor walk that a crash took
    /// instead: the index link the summary reads its stage block off, and the
    /// route's ledger. A recovered walk has never been linked, so this cannot
    /// overwrite a link the normal path wrote. No arrival is recorded — the
    /// engine's arrival numbers died with the process.
    private static func rebindWay(checkpoint: WalkCheckpoint, walkUUID: UUID?, store: WayStore) {
        guard let wayId = checkpoint.wayId, let walkUUID,
              let way = rebuiltOwnWay(id: wayId, store: store) ?? store.load(id: wayId) else { return }
        try? store.link(walkUUID: walkUUID, to: wayId, arrival: nil)
        guard let stage = way.stage else { return }
        PilgrimageLedgerStore(store: store).record(
            stage: stage, outcome: checkpoint.honorOutcome, at: checkpoint.checkpointDate)
    }

    /// An own walk's Way is saved when the walk ends, so a crash on a first
    /// honoring leaves none, and on a later one leaves the Way of the time
    /// before. Both are built again from the walk they came from.
    private static func rebuiltOwnWay(id: String, store: WayStore) -> Way? {
        let prefix = "walk:"
        guard id.hasPrefix(prefix), let uuid = UUID(uuidString: String(id.dropFirst(prefix.count))),
              let source = try? DataManager.dataStack.fetchOne(From<Walk>().where(\._uuid == uuid)),
              let way = OwnWalkWayBuilder.make(from: source) else { return nil }
        do {
            try store.save(way)
            return way
        } catch {
            print("\(tag) RECOVERY — own Way not saved: \(error)")
            return nil
        }
    }

    /// The Way a crashed walk was honoring, for whoever must not treat it as
    /// unwalked before recovery has linked it. Nil with no checkpoint.
    static func checkpointWayId() -> String? {
        struct Honored: Decodable { let wayId: String? }
        guard let data = try? Data(contentsOf: checkpointFileURL()) else { return nil }
        return (try? JSONDecoder().decode(Honored.self, from: data))?.wayId
    }

    /// Decodes and validates the checkpoint at `url`. Returns nil — after
    /// deleting the file — when it is undecodable, from an unsupported
    /// schema version, or stale (its walk is already in the database).
    private static func decodeRecoverableCheckpoint(at url: URL) -> WalkCheckpoint? {
        let checkpoint: WalkCheckpoint
        do {
            let data = try Data(contentsOf: url)
            checkpoint = try JSONDecoder().decode(WalkCheckpoint.self, from: data)
            print("\(tag) RECOVERY — decoded: schema=\(checkpoint.schemaVersion), walkUUID=\(checkpoint.walkUUID.uuidString.prefix(8))..., checkpointDate=\(checkpoint.checkpointDate)")
        } catch {
            print("\(tag) RECOVERY FAILED — decode error: \(error)")
            try? FileManager.default.removeItem(at: url)
            return nil
        }

        guard Self.supportedSchemaVersions.contains(checkpoint.schemaVersion) else {
            print("\(tag) RECOVERY FAILED — unsupported schemaVersion: \(checkpoint.schemaVersion) (this build supports \(Self.supportedSchemaVersions))")
            try? FileManager.default.removeItem(at: url)
            return nil
        }

        if DataManager.objectHasDuplicate(uuid: checkpoint.walkUUID, objectType: Walk.self) {
            print("\(tag) RECOVERY — stale checkpoint (walk already saved), deleting")
            try? FileManager.default.removeItem(at: url)
            return nil
        }

        return checkpoint
    }

    private static func makeRecoveredWalk(from checkpoint: WalkCheckpoint) -> NewWalk {
        let walk = checkpoint.walk
        let recovered = NewWalk(
            workoutType: walk.workoutType,
            distance: walk.distance,
            steps: walk.steps,
            startDate: walk.startDate,
            endDate: walk.endDate,
            isRace: walk.isRace,
            comment: walk.comment,
            isUserModified: walk.isUserModified,
            finishedRecording: false,
            heartRates: walk._heartRates,
            routeData: walk._routeData,
            pauses: walk._pauses,
            workoutEvents: walk._workoutEvents,
            voiceRecordings: walk._voiceRecordings,
            activityIntervals: walk._activityIntervals,
            waypoints: walk._waypoints,
            weatherCondition: walk.weatherCondition,
            weatherTemperature: walk.weatherTemperature,
            weatherHumidity: walk.weatherHumidity,
            weatherWindSpeed: walk.weatherWindSpeed
        )
        recovered.uuid = checkpoint.walkUUID
        return recovered
    }

    static func extractRecordingDirectoryUUID(from walk: TempWalk) -> UUID? {
        for recording in walk._voiceRecordings {
            let components = recording.fileRelativePath.split(separator: "/")
            if components.count >= 2, let dirUUID = UUID(uuidString: String(components[1])) {
                return dirUUID
            }
        }
        return nil
    }

    private static func reconnectOrphanedRecordings(walk: TempWalk, walkUUID: UUID) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let recordingsDir = docs.appendingPathComponent("Recordings/\(walkUUID.uuidString)")

        guard FileManager.default.fileExists(atPath: recordingsDir.path) else {
            print("\(tag) ORPHAN SCAN — no recordings directory for \(walkUUID.uuidString.prefix(8))...")
            return
        }

        let existingPaths = Set(walk.voiceRecordings.map { $0.fileRelativePath })

        guard let files = try? FileManager.default.contentsOfDirectory(
            at: recordingsDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }

        var orphans: [TempVoiceRecording] = []

        for file in files where file.pathExtension == "m4a" {
            let relativePath = "Recordings/\(walkUUID.uuidString)/\(file.lastPathComponent)"
            guard !existingPaths.contains(relativePath) else { continue }

            let duration = defaultDurationProbe(file)
            guard duration > 0 else { continue }

            let modDate = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            let startDate = modDate.addingTimeInterval(-duration)

            let recording = TempVoiceRecording(
                uuid: UUID(),
                startDate: startDate,
                endDate: modDate,
                duration: duration,
                fileRelativePath: relativePath
            )
            orphans.append(recording)
            print("\(tag) ORPHAN FOUND — \(file.lastPathComponent), duration: \(String(format: "%.1f", duration))s")
        }

        if !orphans.isEmpty {
            walk.appendVoiceRecordings(orphans)
            print("\(tag) ORPHAN SCAN — reconnected \(orphans.count) recording(s)")
        }
    }
}
