import Foundation
import OSLog

/// Setting up a backlog in a new folder.
extension ProjectList {
    /// Creates the templates, commits, queues the push and opens the new board.
    /// On failure returns the text for the card, otherwise `nil`.
    /// - Parameter replacing: Path of the project that was listed without a backlog so far.
    ///   The new backlog replaces it, so the project does not show up twice.
    func installBacklog(_ setup: BacklogSetup, in folder: URL, replacing oldPath: String? = nil) async -> String? {
        do {
            let outcome = try await BacklogInstaller.installInBackground(setup, in: folder)
            if case .committed(let root) = outcome.git { PushQueue.shared.schedule(root) }
            Self.setupLog.notice("Backlog set up: \(outcome.created.count, privacy: .public) files created, \(outcome.skipped.count, privacy: .public) already there")
            let newPath = Project.normalize(outcome.backlogURL.path(percentEncoded: false))
            if let oldPath, oldPath == newPath {
                // Empty `backlog/` folder: the path stays, the board now reads the new `board.yml`.
                await project(atPath: oldPath).flatMap(store(for:))?.reload()
            } else if let oldPath, project(atPath: oldPath) != nil {
                await relocate(from: oldPath, to: outcome.backlogURL)
            }
            await add(outcome.backlogURL)
            if case .commitFailed(let reason) = outcome.git {
                project(atPath: newPath).flatMap(store(for:))?.notice = Notice(
                    kind: .error, text: String(localized: "Backlog created but not committed (\(reason)). Please commit it yourself."))
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    nonisolated static let setupLog = Logger(subsystem: "com.maxsteinwender.Bosun", category: "BacklogSetup")
}
