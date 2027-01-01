import Foundation
import OSLog

/// Sync with the remote: fetch, let `SyncPolicy` decide, then pull or show a notice.
extension BoardStore {
    /// Who started the sync. Only `manual` may pull code too.
    enum SyncTrigger: Equatable, Sendable {
        case open, background, activation, manual, pushRejected, beforeNewTicket
    }

    /// Setting "Pull new tickets automatically", on by default.
    static let autoPullKey = "autoPullTickets"
    /// Sync in the background while Bosun is running.
    static let backgroundSyncInterval: Duration = .seconds(300)
    /// When Bosun comes to the front or the background sync runs, at most this often.
    static let minimumSyncSpacing: TimeInterval = 60

    var autoPull: Bool { autoPullOverride ?? UserDefaults.standard.object(forKey: Self.autoPullKey) as? Bool ?? true }

    /// What the remote is called in texts: "GitHub", "GitLab" or "the remote".
    var remotePlace: String { remoteHost?.placeName ?? RemoteHost.unnamedPlace }

    /// Fetches from the remote and acts according to `SyncPolicy`. Without Git or an upstream nothing happens.
    func syncWithRemote(_ trigger: SyncTrigger, now: Date = .now) async {
        if repoRoot == nil, trigger == .activation {
            // Maybe there is a repo now, or Git has just been installed.
            await connectRepo()
            return
        }
        guard let repoRoot, let backlogURL else { return }
        if trigger == .activation || trigger == .background,
           let last = lastRemoteAttempt, now.timeIntervalSince(last) < Self.minimumSyncSpacing { return }
        lastRemoteAttempt = now
        if trigger == .manual { isUpdatingFromRemote = true }
        defer { if trigger == .manual { isUpdatingFromRemote = false } }

        // Don't wait long before a new ticket: offline, work continues locally.
        let timeout: TimeInterval = trigger == .beforeNewTicket ? 8 : 120
        let outcome = await RepoGate.network.run(repoRoot) {
            await Blocking.run { Self.fetchAndRead(repoRoot: repoRoot, backlogURL: backlogURL, timeout: timeout) }
        }
        // Another folder has been opened in the meantime: the result no longer belongs here.
        guard backlogURL == self.backlogURL else { return }
        switch outcome {
        case .noUpstream:
            remoteState = .unknown
        case .failed(let output):
            remoteState = .unreachable(reason: RemoteState.reason(from: output), needsSignIn: RemoteState.needsSignIn(output))
            Self.log.notice("Sync with \(self.remotePlace, privacy: .public) failed: \(RemoteState.reason(from: output), privacy: .public)")
        case .read(let status):
            lastRemoteCheck = now
            await act(on: status, trigger: trigger)
        }
    }

    /// A click on "Update" or "Try Again".
    func updateFromRemote() async {
        await syncWithRemote(.manual)
    }

    private enum FetchOutcome: Sendable {
        case noUpstream
        case failed(String)
        case read(RemoteStatus)
    }

    nonisolated private static func fetchAndRead(repoRoot: URL, backlogURL: URL, timeout: TimeInterval) -> FetchOutcome {
        guard GitClient.hasUpstream(in: repoRoot) else { return .noUpstream }
        do {
            try GitClient.fetch(in: repoRoot, timeout: timeout)
            return .read(try RemoteStatus.read(repoRoot: repoRoot, backlogURL: backlogURL))
        } catch let error as GitClient.CommandError {
            return .failed(error.output)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func act(on status: RemoteStatus, trigger: SyncTrigger) async {
        // The user has pushed in the meantime, or the branch now exists on the remote: check again.
        if case .held(let hold) = pushState, let repoRoot,
           hold == .noUpstream || status.localSubjects.allSatisfy(SyncPolicy.isBosunCommit) { pushQueue.schedule(repoRoot) }
        let decision = SyncPolicy.decide(status, autoPull: autoPull, manual: trigger == .manual)
        switch decision {
        case .upToDate:
            remoteState = .upToDate
            // A rejected push waits for the pull. If someone else was faster, it goes out now.
            if status.ahead > 0, pushState == .waitingForUpdate, let repoRoot { pushQueue.schedule(repoRoot) }
        case .offerUpdate:
            remoteState = .incoming(status)
        case .blocked(let paths):
            remoteState = .blocked(paths: paths, status: status)
        case .needsManualMerge(let problem):
            remoteState = .diverged(problem, status: status)
        case .fastForward:
            await pull(status, rebase: false)
        case .rebaseOwnCommits:
            await pull(status, rebase: true)
        }
        Self.log.notice("Sync (\(String(describing: trigger), privacy: .public)): \(status.behind) behind, \(status.ahead) ahead of \(self.remotePlace, privacy: .public) → \(String(describing: decision), privacy: .public)")
    }

    private func pull(_ status: RemoteStatus, rebase: Bool) async {
        guard let repoRoot else { return }
        let added = status.addedTickets.map(\.fileName)
        // New tickets from the remote are not an outside status change: they get "New" and a notice of their own.
        let suppressed = Set(added).subtracting(ownWrites)
        ownWrites.formUnion(suppressed)
        defer { ownWrites.subtract(suppressed) }

        let failure: String? = await RepoGate.network.run(repoRoot) {
            await RepoGate.shared.run(repoRoot) {
                await Blocking.run {
                    do {
                        if rebase { try GitClient.rebaseOntoUpstream(in: repoRoot) } else { try GitClient.fastForward(in: repoRoot) }
                        return nil
                    } catch let error as GitClient.CommandError {
                        return error.output
                    } catch {
                        return error.localizedDescription
                    }
                }
            }
        }
        if let failure {
            Self.log.error("Pull from \(self.remotePlace, privacy: .public) failed: \(failure, privacy: .public)")
            remoteState = rebase ? .diverged(.conflict, status: status) : .updateFailed(reason: RemoteState.reason(from: failure), status: status)
            await reload()
            return
        }
        Self.log.notice("Pulled from \(self.remotePlace, privacy: .public): \(status.behind) commits, \(added.count) new tickets\(rebase ? ", own commits on top" : "", privacy: .public)")
        remoteState = .upToDate
        if !added.isEmpty {
            newFromRemote.formUnion(added)
            saveNewFromRemote()
        }
        notice = Notice(kind: .success, text: Self.pulledText(status, place: remotePlace))
        // Own commits that were rejected before go out now.
        if status.ahead > 0 { pushQueue.schedule(repoRoot) }
        await reload()
    }

    /// "3 tickets pulled from GitHub: MKT-12, MKT-13, MKT-14".
    static func pulledText(_ status: RemoteStatus, place: String) -> String {
        let from = place == RemoteHost.unnamedPlace ? String(localized: "from the remote") : String(localized: "from \(place)")
        let added = status.addedTickets.map(\.ticketID)
        if !added.isEmpty {
            let shown = added.prefix(3).joined(separator: ", ") + (added.count > 3 ? String(localized: " and \(added.count - 3) more") : "")
            return added.count == 1 ? String(localized: "1 ticket pulled \(from): \(shown)") : String(localized: "\(added.count) tickets pulled \(from): \(shown)")
        }
        let changed = status.incomingTickets.count
        if changed > 0 { return changed == 1 ? String(localized: "1 ticket updated \(from)") : String(localized: "\(changed) tickets updated \(from)") }
        return String(localized: "Latest changes pulled \(from)")
    }

    /// Writing and committing go through the `RepoGate`, so a fetch or rebase never gets in between.
    func gated<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        guard let repoRoot else { return try await work() }
        return try await RepoGate.shared.runThrowing(repoRoot, work)
    }

    /// IDs already taken on the remote but still missing locally. A new ticket uses none of them.
    var remoteReservedIDs: [String] {
        remoteState.waiting?.incomingTickets.filter { $0.change == .added }.map(\.ticketID) ?? []
    }

    // MARK: "New" badge

    /// The user has opened the card: it is no longer new.
    func markSeen(_ fileName: String) {
        guard newFromRemote.remove(fileName) != nil else { return }
        saveNewFromRemote()
    }

    /// Badges for files that no longer exist are dropped.
    func pruneNewFromRemote() {
        let present = Set(ticketsByColumn.values.joined().map(\.fileURL.lastPathComponent))
        let kept = newFromRemote.intersection(present)
        guard kept != newFromRemote else { return }
        newFromRemote = kept
        saveNewFromRemote()
    }

    private func saveNewFromRemote() {
        guard let backlogURL else { return }
        NewTicketMarks.save(newFromRemote, for: backlogURL.path(percentEncoded: false))
    }
}
