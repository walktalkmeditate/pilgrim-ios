import Foundation

/// Whether what is being read or painted is still wanted. A closed screen or a walk that begins makes it unwanted.
enum EmakiWork {
    @TaskLocal static var isWanted: @Sendable () -> Bool = { !Task.isCancelled }

    static func check() throws {
        if !isWanted() { throw CancellationError() }
    }
}
