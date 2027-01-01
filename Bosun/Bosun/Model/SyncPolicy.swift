import Foundation

/// Decides what Bosun does with the state of the remote. A pure function, so every case is testable.
///
/// Principle: Bosun only pulls on its own if nothing but tickets is incoming. Code is pulled only on click.
/// Never `--force`, `reset`, `stash` or a branch switch; whatever Git can't do cleanly is left to the user.
nonisolated enum SyncPolicy {
    enum Decision: Equatable, Sendable {
        /// Nothing incoming.
        case upToDate
        /// Nothing new locally: pull with a fast-forward.
        case fastForward
        /// Only commits made by Bosun are waiting locally: rebase them on top, then push.
        case rebaseOwnCommits
        /// Code is incoming too (or automatic pulling is off): notice with a button.
        case offerUpdate
        /// Locally modified files are in the way (relative to the repo root).
        case blocked(paths: [String])
        /// There are commits both locally and on the remote that Bosun won't combine on its own.
        case needsManualMerge(MergeProblem)
    }

    enum MergeProblem: Equatable, Sendable {
        /// Commits are also waiting locally that don't come from Bosun or don't only change the backlog.
        case foreignLocalCommits
        /// Bosun's commits could go on top, but there are uncommitted changes to tracked files.
        case uncommittedChanges
        /// The rebase hit a conflict and Bosun aborted it.
        case conflict
    }

    /// - Parameters:
    ///   - autoPull: the "Pull new tickets automatically" setting.
    ///   - manual: the user clicked "Update". Then code may come in too.
    static func decide(_ status: RemoteStatus, autoPull: Bool, manual: Bool) -> Decision {
        guard status.behind > 0 else { return .upToDate }
        let inTheWay = status.uncommittedPaths.filter(Set(status.incomingPaths).contains)
        if !inTheWay.isEmpty { return .blocked(paths: inTheWay) }

        let mayPull = manual || (autoPull && status.incomingOnlyBacklog)
        guard status.ahead > 0 else { return mayPull ? .fastForward : .offerUpdate }

        let onlyOwnCommits = status.localSubjects.allSatisfy(isBosunCommit) && status.localPaths.allSatisfy(status.isInBacklog)
        guard onlyOwnCommits else { return .needsManualMerge(.foreignLocalCommits) }
        guard mayPull else { return .offerUpdate }
        guard !status.hasUncommittedTrackedChanges else { return .needsManualMerge(.uncommittedChanges) }
        return .rebaseOwnCommits
    }

    /// Commits written by Bosun itself end in "(Bosun)" or "(Bosun, …)".
    static func isBosunCommit(_ subject: String) -> Bool {
        subject.hasSuffix("(Bosun)") || subject.contains("(Bosun, ")
    }
}
