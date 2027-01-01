import Foundation
import Observation
import OSLog

/// Pushes commits in the background so cards don't wait for the network.
///
/// After a commit the queue waits briefly; if more arrive, it keeps waiting and then pushes
/// everything at once. If a push fails, it retries later. Never `--force`.
///
/// `git push` always sends the whole branch. So Bosun only pushes on its own if every waiting commit
/// is its own. Someone's unfinished code never goes out without a click.
@Observable
final class PushQueue {
    /// State of a repo, for the icon in the sidebar.
    enum State: Equatable, Sendable {
        case idle
        /// Commits are waiting to be pushed or the push is running.
        case pushing
        /// Last attempt failed, with the reason. Another attempt follows.
        case failed(String)
        /// The remote has commits that are missing locally, so it rejects the push. Pull first,
        /// then Bosun pushes by itself. Not an error, no endless retrying.
        case waitingForUpdate
        /// Bosun does not push on its own here. The commits stay local until the user pushes.
        case held(Hold)
    }

    enum Hold: Equatable, Sendable {
        /// Among the waiting commits are some that Bosun didn't make. The number counts all of them.
        case otherCommits(waiting: Int)
        /// The branch has no counterpart on the remote yet.
        case noUpstream
    }

    static let shared = PushQueue()

    /// Delay after the last commit before pushing.
    @ObservationIgnored let delay: Duration
    /// Delays before the next attempt after an error; after that the last value is kept.
    @ObservationIgnored let retryDelays: [Duration]

    /// Per repo root (path).
    private(set) var states: [String: State] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var failures: [String: Int] = [:]
    /// Successful pushes since launch, for tests (several commits should become one push).
    @ObservationIgnored private(set) var successfulPushes = 0
    /// Called on a failed push, e.g. to show a notice.
    @ObservationIgnored var onFailure: (@MainActor (_ root: String, _ reason: String) -> Void)?
    /// Called when the remote rejects the push because it is ahead. Bosun then pulls.
    @ObservationIgnored var onRejected: (@MainActor (_ root: String) -> Void)?

    init(delay: Duration = .milliseconds(1500), retryDelays: [Duration] = [.seconds(30), .seconds(120), .seconds(600)]) {
        self.delay = delay
        self.retryDelays = retryDelays
    }

    func state(for root: URL?) -> State {
        // Most repos have nothing to push. Don't resolve paths on every redraw of the sidebar for them.
        guard let root, !states.isEmpty else { return .idle }
        return states[Self.key(root)] ?? .idle
    }

    /// Something Bosun still has to push itself. Held commits don't count, they wait for the user.
    var hasPending: Bool { states.values.contains(where: Self.isPending) }

    private static func isPending(_ state: State) -> Bool {
        switch state {
        case .idle, .held: false
        case .pushing, .failed, .waitingForUpdate: true
        }
    }

    /// A new commit in the repo: push after a short delay, several commits are bundled.
    func schedule(_ root: URL) {
        let key = Self.key(root)
        states[key] = .pushing
        start(key, root: root, after: delay)
    }

    /// The user clicked "Push": everything goes out, including commits that are not Bosun's.
    func pushEverything(_ root: URL) {
        let key = Self.key(root)
        states[key] = .pushing
        start(key, root: root, after: .zero, includesOthers: true)
    }

    /// Retry failed pushes immediately (e.g. when Bosun comes to the front).
    func retryFailedNow() {
        for (key, state) in states {
            if case .failed = state { start(key, root: URL(filePath: key, directoryHint: .isDirectory), after: .zero) }
        }
    }

    /// Pushes everything pending right away and waits for it, at most `timeout`. Returns whether all of it went out.
    @discardableResult
    func flushAll(timeout: Duration = .seconds(5)) async -> Bool {
        let keys = states.filter { Self.isPending($0.value) }.map(\.key)
        for key in keys {
            states[key] = .pushing
            start(key, root: URL(filePath: key, directoryHint: .isDirectory), after: .zero)
        }
        let deadline = ContinuousClock.now + timeout
        // Wait while a push is still running. Failed ones count as finished (they stay committed locally).
        while states.values.contains(.pushing), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return !hasPending
    }

    /// Does the repo have commits that are not on the remote yet (e.g. after an error or a restart)? Then push.
    func pushIfAhead(_ root: URL) async {
        if await Self.isAheadInBackground(root) { schedule(root) }
    }

    private func start(_ key: String, root: URL, after wait: Duration, includesOthers: Bool = false) {
        tasks[key]?.cancel()
        tasks[key] = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let self else { return }
            let clock = ContinuousClock()
            let began = clock.now
            let result = await Self.pushInBackground(root, includesOthers: includesOthers)
            guard !Task.isCancelled else { return }
            tasks[key] = nil
            switch result {
            case .success:
                states[key] = .idle
                failures[key] = nil
                successfulPushes += 1
                Self.log.notice("Pushed in \(clock.now - began, privacy: .public): \(key, privacy: .public)")
            case .held(let hold):
                states[key] = .held(hold)
                failures[key] = nil
                Self.log.notice("Not pushed (\(String(describing: hold), privacy: .public)): \(key, privacy: .public)")
            case .rejected:
                states[key] = .waitingForUpdate
                failures[key] = nil
                Self.log.notice("Push rejected, the remote is ahead: \(key, privacy: .public)")
                onRejected?(key)
            case .failure(let reason):
                states[key] = .failed(reason)
                let attempt = failures[key, default: 0]
                failures[key] = attempt + 1
                let retry = retryDelays.isEmpty ? Duration.seconds(60) : retryDelays[min(attempt, retryDelays.count - 1)]
                Self.log.error("Push failed (\(reason, privacy: .public)), next attempt in \(retry, privacy: .public): \(key, privacy: .public)")
                onFailure?(key, reason)
                start(key, root: root, after: retry, includesOthers: includesOthers)
            }
        }
    }

    enum PushResult: Sendable {
        case success
        /// Rejected because the remote has commits that are missing locally (`non-fast-forward`).
        case rejected
        case held(Hold)
        case failure(String)
    }

    /// Pushes if there is an upstream. In a repo without any remote there is nothing to do.
    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    /// Goes through `RepoGate.network`: never at the same time as a fetch or rebase in the same repo.
    static func pushInBackground(_ root: URL, includesOthers: Bool = false) async -> PushResult {
        await RepoGate.network.run(root) {
            await Blocking.run {
                guard GitClient.hasUpstream(in: root) else { return GitClient.hasRemote(in: root) ? .held(.noUpstream) : .success }
                do {
                    let waiting = try GitClient.unpushedSubjects(in: root)
                    if waiting.isEmpty { return .success }
                    if !includesOthers, !waiting.allSatisfy(SyncPolicy.isBosunCommit) {
                        return .held(.otherCommits(waiting: waiting.count))
                    }
                    try GitClient.push(in: root)
                    return .success
                } catch let error as GitClient.CommandError where isRejectedAsBehind(error.output) {
                    return .rejected
                } catch {
                    return .failure(error.localizedDescription)
                }
            }
        }
    }

    /// Git reports a push that would overwrite newer commits on the remote with "rejected" and
    /// "fetch first" or "non-fast-forward".
    nonisolated static func isRejectedAsBehind(_ output: String) -> Bool {
        output.contains("rejected") && (output.contains("fetch first") || output.contains("non-fast-forward"))
    }

    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    static func isAheadInBackground(_ root: URL) async -> Bool {
        await Blocking.run {
            guard GitClient.hasUpstream(in: root),
                  let count = try? GitClient.run(["rev-list", "--count", "@{u}..HEAD"], in: root) else { return false }
            return (Int(count.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) > 0
        }
    }

    nonisolated static func key(_ root: URL) -> String {
        root.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
    }

    static let log = Logger(subsystem: "com.maxsteinwender.Bosun", category: "PushQueue")
}
