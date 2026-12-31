import AppIntents
import Foundation

/// Opens the app where a walk begins. It starts nothing by itself, because a pocket may have pressed it.
///
/// For Control Center, the Lock Screen, the Action button, Shortcuts and Siri. It belongs to the app and to the widget, or the system would
/// not open the app for it.
struct WalkIntent: AppIntent {
    static let title: LocalizedStringResource = "Walk"
    static let description = IntentDescription("Opens Pilgrim where a walk begins.")
    static let openAppWhenRun = true

    /// When somebody asked for it. The app may still be starting, or somebody may be in its first setup, and then it is soon too late.
    @MainActor static var asked: Date?

    @MainActor
    func perform() async throws -> some IntentResult {
        Self.asked = Date()
        NotificationCenter.default.post(name: .pilgrimOpenHome, object: nil)
        return .result()
    }

    /// True once for each time.
    @MainActor
    static func take(now: Date = Date()) -> Bool {
        defer { asked = nil }
        return asked.map { now.timeIntervalSince($0) < 60 } ?? false
    }
}
