import Foundation

/// A change to a ticket, from the file to the push.
nonisolated enum TicketChange {
    nonisolated struct Outcome: Equatable, Sendable {
        enum GitResult: Equatable, Sendable {
            /// Committed. The push happens afterwards in the background via the `PushQueue`.
            case committed(root: URL)
            case commitFailed(String)
            /// There was nothing Git could do. Not an error.
            case notCommitted(Reason)
        }

        enum Reason: Equatable, Sendable {
            case noRepository, ignored, gitMissing

            var text: String {
                switch self {
                case .noRepository: String(localized: "not a Git repo, not committed")
                case .ignored: String(localized: "ignored by Git, not committed")
                case .gitMissing: String(localized: "Git is not installed, not committed")
                }
            }
        }

        let newURL: URL
        let git: GitResult
    }

    /// Writes the file (throws on a conflict without changing anything) and commits. The push happens
    /// afterwards in the background. Git errors don't throw: the file is already changed by then, the result says
    /// what's missing.
    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    static func apply(
        field: String?,
        value: String,
        to ticket: Ticket,
        moveTo destinationFolder: URL?,
        commitMessage: String
    ) async throws -> Outcome {
        try await Blocking.runThrowing {
            let newURL = try TicketWriter.write(field: field, value: value, to: ticket, moveTo: destinationFolder)
            let paths = newURL == ticket.fileURL ? [newURL] : [ticket.fileURL, newURL]
            return Outcome(newURL: newURL, git: commit(paths: paths, message: commitMessage))
        }
    }

    /// Commits exactly these paths. Never throws, the result says what worked. Also used for new tickets.
    static func commit(paths: [URL], message: String) -> Outcome.GitResult {
        guard GitClient.executableURL != nil else { return .notCommitted(.gitMissing) }
        do {
            // The last path is where the file is now. The folder of the first one could be gone.
            guard let current = paths.last, let root = try GitClient.findRepoRoot(for: current) else { return .notCommitted(.noRepository) }
            guard try GitClient.commit(paths: paths, message: message, in: root) else { return .notCommitted(.ignored) }
            return .committed(root: root)
        } catch {
            return .commitFailed(error.localizedDescription)
        }
    }
}
