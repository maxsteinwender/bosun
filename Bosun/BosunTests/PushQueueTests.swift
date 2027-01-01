import Foundation
import Testing
@testable import Bosun

/// Pushing in the background, on temp repos with a local bare remote.
/// Serialized: Git pushes running in parallel occasionally exceeded the 10 s wait under load.
@MainActor
@Suite(.serialized)
struct PushQueueTests {
    private let schema = BoardSchema.standard

    private func remoteSubject(_ repo: GitClientTests.TemporaryRepo) throws -> String {
        try GitClient.run(["log", "-1", "--format=%s"], in: repo.remote.url).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func openStore(_ repo: GitClientTests.TemporaryRepo, queue: PushQueue) async -> BoardStore {
        let store = BoardStore()
        store.pushQueue = queue
        await store.open(repo.backlog)
        return store
    }

    /// Waits at most `timeout` until the condition is true.
    private func waitUntil(timeout: Duration = .seconds(60), _ condition: () throws -> Bool) async rethrows {
        let deadline = ContinuousClock.now + timeout
        while try !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func moveReturnsBeforePushAndQuickMovesBecomeOnePush() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        // Generous, so that three moves fall into one waiting window even with the full test load.
        let queue = PushQueue(delay: .seconds(2))
        let store = await openStore(repo, queue: queue)
        let review = try #require(store.tickets(withStatus: "review").first)
        let blocked = try #require(store.tickets(withStatus: "blocked").first)

        await store.move(review, to: "done")
        // The card is free, the push is still pending.
        #expect(store.pushState == .pushing)
        #expect(try remoteSubject(repo) == "Initial")
        await store.move(blocked, to: "open")
        await store.undoLastChange()

        await waitUntil { queue.state(for: store.repoRoot) == .idle }
        #expect(queue.successfulPushes == 1)
        #expect(try remoteSubject(repo).contains("(Bosun, undo)"))
        #expect(try repo.git("rev-parse", "HEAD") == repo.git("rev-parse", "@{u}"))
    }

    @Test(.timeLimit(.minutes(1)))
    func failedPushIsRetriedAndReported() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let queue = PushQueue(delay: .milliseconds(100), retryDelays: [.seconds(60)])
        var reported: [String] = []
        queue.onFailure = { _, reason in reported.append(reason) }
        let store = await openStore(repo, queue: queue)
        let ticket = try #require(store.tickets(withStatus: "blocked").first)

        // Remote briefly gone: the push fails, the commit stays local.
        let away = repo.remote.url.deletingLastPathComponent().appending(path: "remote-weg-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: repo.remote.url, to: away)
        await store.move(ticket, to: "open")
        await waitUntil { if case .failed = store.pushState { true } else { false } }
        guard case .failed = store.pushState else {
            Issue.record("Expected: failed, got: \(store.pushState)")
            return
        }
        #expect(reported.count == 1)
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-2: status blocked → open"))

        // Remote is back, Bosun comes to the front: retry immediately.
        try FileManager.default.moveItem(at: away, to: repo.remote.url)
        queue.retryFailedNow()
        await waitUntil { store.pushState == .idle }
        #expect(store.pushState == .idle)
        #expect(try remoteSubject(repo).contains("X-2: status blocked → open"))
    }

    @Test(.timeLimit(.minutes(1)))
    func commitsAheadOfRemoteArePushedWhenProjectOpens() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        // A commit that was never pushed (e.g. Bosun was quit before).
        try repo.root.write("backlog/X-3-c.md", "---\nid: X-3\nstatus: open\n---\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "X-3: new ticket (Bosun)")
        let queue = PushQueue(delay: .milliseconds(100))

        _ = await openStore(repo, queue: queue)

        try await waitUntil { try remoteSubject(repo) == "X-3: new ticket (Bosun)" }
        #expect(try remoteSubject(repo) == "X-3: new ticket (Bosun)")
    }

    @Test(.timeLimit(.minutes(1)))
    /// 10 s are enough again since Git no longer occupies the shared thread pool.
    func flushPushesRightAwayAndRepoWithoutRemoteNeverFails() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let queue = PushQueue(delay: .seconds(60))   // would otherwise wait a minute
        let store = await openStore(repo, queue: queue)
        await store.move(try #require(store.tickets(withStatus: "blocked").first), to: "open")
        // Only an upper limit: the full test run starts hundreds of Git processes at once.
        #expect(await queue.flushAll(timeout: .seconds(60)))
        #expect(try remoteSubject(repo).contains("X-2"))

        let local = try GitClientTests.TemporaryRepo(withRemote: false)
        let localStore = await openStore(local, queue: queue)
        await localStore.move(try #require(localStore.tickets(withStatus: "blocked").first), to: "open")
        #expect(await queue.flushAll(timeout: .seconds(60)))
        #expect(localStore.pushState == .idle)
    }

    @Test(.timeLimit(.minutes(1)))
    func commitsOfTheUserAreOnlyPushedOnClick() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.root.write("app.swift", "unfinished")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "WIP")
        let queue = PushQueue(delay: .milliseconds(50))
        let store = await openStore(repo, queue: queue)
        await waitUntil { store.pushState == .held(.otherCommits(waiting: 1)) }

        // A card on top does not take the user's commit along.
        await store.move(try #require(store.tickets(withStatus: "blocked").first), to: "open")
        await waitUntil { store.pushState == .held(.otherCommits(waiting: 2)) }
        #expect(store.pushState == .held(.otherCommits(waiting: 2)))
        #expect(!queue.hasPending)
        #expect(try remoteSubject(repo) == "Initial")

        queue.pushEverything(try #require(store.repoRoot))
        await waitUntil { store.pushState == .idle }
        #expect(try remoteSubject(repo).contains("X-2: status blocked → open"))
    }

    @Test(.timeLimit(.minutes(1)))
    func branchWithoutUpstreamIsShownInsteadOfLookingPushed() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.git("switch", "-q", "-c", "feature")
        let queue = PushQueue(delay: .milliseconds(50))
        let store = await openStore(repo, queue: queue)
        await store.move(try #require(store.tickets(withStatus: "blocked").first), to: "open")
        await waitUntil { store.pushState == .held(.noUpstream) }
        #expect(store.pushState == .held(.noUpstream))
    }
}
