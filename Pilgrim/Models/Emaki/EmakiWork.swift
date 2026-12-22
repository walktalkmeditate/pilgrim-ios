import Foundation

/// Whether what is being read or painted is still wanted. A closed screen or a walk that begins makes it unwanted.
enum EmakiWork {
    /// A type of its own, because optimized builds from Xcode 26 crash on a task-local that holds a bare closure:
    /// the runtime cannot find the type they ask it for.
    struct Asking: Sendable {
        let isWanted: @Sendable () -> Bool
    }

    @TaskLocal static var asking = Asking { !Task.isCancelled }

    static func isWanted() -> Bool { asking.isWanted() }

    static func check() throws {
        if !isWanted() { throw CancellationError() }
    }
}
