import Foundation

/// A ticket has moved to another column. The banner, the notification
/// and the history all show this one model.
nonisolated struct StatusChange: Identifiable, Hashable, Sendable {
    /// Who made the change. Only known if it comes from the Git history.
    enum Author: String, Sendable {
        case bosun, claude, hand
    }

    let id = UUID()
    /// Path of the project (backlog folder), set by `ProjectList`.
    var projectPath = ""
    let ticketID: String
    let title: String
    /// Bosun uses this to find the ticket again, even after it has been moved.
    let fileName: String
    /// Previous column (`Column.id`), `nil` for a new ticket.
    let from: String?
    let fromTitle: String?
    let to: String
    let toTitle: String
    let date: Date
    var author: Author?
    /// Commit hash if the change comes from the Git history.
    var commit: String?

    /// "APP-44: In Progress → Review" or "APP-44: new in Open".
    var summary: String {
        if let fromTitle { "\(ticketID): \(fromTitle) → \(toTitle)" } else { String(localized: "\(ticketID): new in \(toTitle)") }
    }

    /// Which tickets changed column or are new between two states.
    /// Compared by file name, so just moving a file to `done/` is not a change.
    /// Deleted tickets and files in `ignoring` (just written by Bosun itself) don't count.
    static func diff(
        old: [Ticket], new: [Ticket], schema: BoardSchema, ignoring: Set<String> = [], at date: Date = .now
    ) -> [StatusChange] {
        let before = Dictionary(old.map { ($0.fileURL.lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
        return new.compactMap { ticket in
            let fileName = ticket.fileURL.lastPathComponent
            guard !ignoring.contains(fileName) else { return nil }
            let to = column(of: ticket, in: schema)
            let from = before[fileName].map { column(of: $0, in: schema) }
            guard from?.id != to.id else { return nil }
            return StatusChange(
                ticketID: ticket.ticketID,
                title: ticket.title,
                fileName: fileName,
                from: from?.id,
                fromTitle: from?.title,
                to: to.id,
                toTitle: to.title,
                date: date
            )
        }
        .sorted { $0.ticketID.localizedStandardCompare($1.ticketID) == .orderedAscending }
    }

    private static func column(of ticket: Ticket, in schema: BoardSchema) -> BoardSchema.Column {
        ticket.isInTrash ? BoardSchema.trashColumn : schema.column(forStatus: ticket.status)
    }
}

/// The notice at the top right: one or more changes that came in shortly after one another.
nonisolated struct ChangeAlert: Identifiable, Equatable, Sendable {
    let id = UUID()
    var changes: [StatusChange]
    var updated: Date

    /// Toggle in the settings.
    static let storageKey = "showChangeToasts"
    /// Changes that arrive within this time after the last one go into the same notice.
    static let mergeWindow: TimeInterval = 2
}
