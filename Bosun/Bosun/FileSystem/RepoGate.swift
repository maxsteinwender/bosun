import Foundation

/// Lets only one of Bosun's Git operations run per repo at a time, so that a commit never lands in the middle
/// of a rebase and no two processes write the same ref.
///
/// There are two gates, so that a card never waits for the network: `shared` for everything that changes files or
/// commits, `network` for fetch and push. Pulling needs both, always `network` first.
///
/// An `actor` is a class whose state is only changed one access at a time. Whoever wants something from it
/// waits with `await` for their turn.
actor RepoGate {
    static let shared = RepoGate()
    static let network = RepoGate()

    /// Per repo, the most recently queued operation. A new one waits until it is finished.
    private var tails: [String: Task<Void, Never>] = [:]

    func run<T: Sendable>(_ root: URL, _ work: @escaping @Sendable () async -> T) async -> T {
        let key = PushQueue.key(root)
        let previous = tails[key]
        let task = Task<T, Never> {
            await previous?.value
            return await work()
        }
        tails[key] = Task { _ = await task.value }
        return await task.value
    }

    func runThrowing<T: Sendable>(_ root: URL, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        let result: Result<T, any Error> = await run(root) {
            do { return .success(try await work()) } catch { return .failure(error) }
        }
        return try result.get()
    }
}
