import Foundation

/// How the local repo relates to the remote after a `git fetch`: what is incoming, what still has to go out,
/// and what is modified locally. `SyncPolicy` uses this to decide whether Bosun may pull on its own.
nonisolated struct RemoteStatus: Equatable, Sendable {
    /// A ticket that is new, changed or deleted on the remote.
    nonisolated struct IncomingTicket: Equatable, Sendable, Identifiable {
        enum Change: Equatable, Sendable { case added, modified, deleted }

        let fileName: String
        let ticketID: String
        let title: String
        let change: Change
        var id: String { fileName }
    }

    /// Local commits the remote doesn't have yet.
    var ahead = 0
    /// Commits on the remote that are missing locally.
    var behind = 0
    /// Files changed on the remote since the common base, relative to the repo root.
    var incomingPaths: [String] = []
    var incomingTickets: [IncomingTicket] = []
    /// Files and messages of the local commits that are not on the remote yet.
    var localPaths: [String] = []
    var localSubjects: [String] = []
    /// Locally modified or new files that are not committed (relative to the repo root).
    var uncommittedPaths: [String] = []
    /// Is any of them a file Git already tracks? Then a rebase is not possible.
    var hasUncommittedTrackedChanges = false
    /// Backlog folder relative to the repo root, with a trailing `/`. Empty if the backlog is the root.
    var backlogPrefix = ""

    /// Do the incoming commits only change files in the backlog folder?
    var incomingOnlyBacklog: Bool { incomingPaths.allSatisfy(isInBacklog) }

    var addedTickets: [IncomingTicket] { incomingTickets.filter { $0.change == .added } }

    func isInBacklog(_ path: String) -> Bool {
        backlogPrefix.isEmpty || path.hasPrefix(backlogPrefix)
    }

    /// For the notice and the sidebar: "3 new tickets", "1 new, 2 changed tickets" or "2 new commits".
    var summary: String {
        let added = addedTickets.count
        let changed = incomingTickets.count - added
        if added == 0 && changed == 0 {
            return behind == 1 ? String(localized: "1 new commit") : String(localized: "\(behind) new commits")
        }
        if changed == 0 {
            return added == 1 ? String(localized: "1 new ticket") : String(localized: "\(added) new tickets")
        }
        if added == 0 {
            return changed == 1 ? String(localized: "1 changed ticket") : String(localized: "\(changed) changed tickets")
        }
        let addedText = added == 1 ? String(localized: "1 new") : String(localized: "\(added) new")
        let changedText = changed == 1 ? String(localized: "1 changed") : String(localized: "\(changed) changed")
        return String(localized: "\(addedText), \(changedText) tickets")
    }

    /// Number for the sidebar: incoming tickets, or the commits if there are no tickets.
    var badgeCount: Int { incomingTickets.isEmpty ? behind : incomingTickets.count }

    /// Reads the state after a fetch. Throws if the branch has no upstream.
    static func read(repoRoot: URL, backlogURL: URL) throws -> RemoteStatus {
        var status = RemoteStatus()
        let relative = GitClient.relativePath(of: backlogURL, in: repoRoot)
        status.backlogPrefix = relative.isEmpty || relative.hasPrefix("/") ? "" : relative.hasSuffix("/") ? relative : relative + "/"

        let counts = try GitClient.run(["rev-list", "--left-right", "--count", "HEAD...@{u}"], in: repoRoot)
            .split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        status.ahead = counts.first ?? 0
        status.behind = counts.count > 1 ? counts[1] : 0

        if status.behind > 0 {
            let diff = try GitClient.run(["diff", "--name-status", "--no-renames", "-z", "HEAD...@{u}"], in: repoRoot)
            for (code, path) in pairs(diff) {
                status.incomingPaths.append(path)
                if let ticket = incomingTicket(code: code, path: path, status: status, repoRoot: repoRoot) {
                    status.incomingTickets.append(ticket)
                }
            }
        }
        if status.ahead > 0 {
            status.localSubjects = try GitClient.unpushedSubjects(in: repoRoot)
            status.localPaths = try GitClient.run(["diff", "--name-only", "--no-renames", "-z", "@{u}...HEAD"], in: repoRoot)
                .split(separator: "\0").map(String.init)
        }

        // Porcelain format: "XY path", for renames the old path follows as a separate entry.
        var entries = try GitClient.run(["status", "--porcelain", "-z", "--untracked-files=all"], in: repoRoot)
            .split(separator: "\0", omittingEmptySubsequences: true).map(String.init)[...]
        while let entry = entries.popFirst(), entry.count > 3 {
            let code = entry.prefix(2)
            status.uncommittedPaths.append(String(entry.dropFirst(3)))
            if code != "??" { status.hasUncommittedTrackedChanges = true }
            if code.contains("R") || code.contains("C") { _ = entries.popFirst() }
        }
        return status
    }

    /// `git diff --name-status -z` returns kind and path alternately.
    private static func pairs(_ output: String) -> [(String, String)] {
        let parts = output.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)
        return stride(from: 0, to: parts.count - 1, by: 2).map { (parts[$0], parts[$0 + 1]) }
    }

    /// Ticket files in the backlog (including `done/`, `trash/`), with ID and title as they are on the remote.
    private static func incomingTicket(code: String, path: String, status: RemoteStatus, repoRoot: URL) -> IncomingTicket? {
        let fileName = (path as NSString).lastPathComponent
        guard status.isInBacklog(path), fileName.lowercased().hasSuffix(".md"), fileName != "README.md" else { return nil }
        let change: IncomingTicket.Change = code.hasPrefix("A") ? .added : code.hasPrefix("D") ? .deleted : .modified
        let fallbackID = TicketParser.ticketID(fromFileName: fileName) ?? fileName
        guard change != .deleted, let text = try? GitClient.run(["show", "@{u}:\(path)"], in: repoRoot) else {
            return IncomingTicket(fileName: fileName, ticketID: fallbackID, title: "", change: change)
        }
        let fingerprint = FileFingerprint(data: Data(text.utf8), modificationDate: .now)
        let fileURL = repoRoot.appending(path: path)
        guard case .ticket(let ticket) = TicketParser.parse(text: text, fileURL: fileURL, isInDoneFolder: false, fingerprint: fingerprint) else {
            return nil
        }
        return IncomingTicket(fileName: fileName, ticketID: ticket.ticketID, title: ticket.title, change: change)
    }
}
