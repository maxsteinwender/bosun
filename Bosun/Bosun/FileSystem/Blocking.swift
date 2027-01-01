import Foundation

/// Runs blocking work (mainly Git calls) outside of Swift's shared thread pool.
///
/// `async` tasks run on a few threads, about one per processor core. If code there waits for `git`,
/// the thread is occupied for that long; with many Git calls at once the whole app waits. Dispatch, in contrast,
/// starts more threads as needed. `withCheckedContinuation` is the bridge back into the `async` world.
nonisolated enum Blocking {
    private static let queue = DispatchQueue(label: "com.maxsteinwender.Bosun.blocking", qos: .userInitiated, attributes: .concurrent)

    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    static func runThrowing<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work() }) }
        }
    }
}
