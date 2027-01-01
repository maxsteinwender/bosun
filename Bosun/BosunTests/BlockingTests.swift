import Foundation
import Testing
@testable import Bosun

/// Blocking work does not occupy Swift's shared thread pool.
struct BlockingTests {
    /// Three times as many blocking tasks as CPU cores, 1 s each. A small task next to them
    /// must still run right away. If the work ran on the shared pool, it would wait up to 1 s.
    @Test(.timeLimit(.minutes(1)))
    func blockingWorkLeavesThePoolFree() async {
        let count = ProcessInfo.processInfo.activeProcessorCount * 3
        async let jobs: Void = withTaskGroup(of: Void.self) { group in
            for _ in 0..<count {
                group.addTask { await Blocking.run { Thread.sleep(forTimeInterval: 1) } }
            }
        }
        // Give the tasks time to occupy their threads.
        try? await Task.sleep(for: .milliseconds(150))

        let clock = ContinuousClock()
        let start = clock.now
        let sum = await Task.detached { (1...1000).reduce(0, +) }.value
        let elapsed = clock.now - start

        #expect(sum == 500_500)
        #expect(elapsed < .milliseconds(300), "small task waited \(elapsed)")
        await jobs
    }

    @Test func returnsValuesAndErrors() async throws {
        struct Failure: Error {}
        #expect(await Blocking.run { 42 } == 42)
        await #expect(throws: Failure.self) { try await Blocking.runThrowing { throw Failure() } }
    }
}
