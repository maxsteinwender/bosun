import Foundation

/// A ticket ID that occurs more than once in the backlog. This happens when Bosun and another tool
/// (e.g. an automation on another machine) hand out the same next number at the same time. Dependencies and
/// "Copy ID" may then point to the wrong ticket.
nonisolated struct DuplicateTicketID: Hashable, Sendable, Identifiable {
    let ticketID: String
    /// File names, alphabetical.
    let fileNames: [String]

    var id: String { ticketID }

    /// "MKT-12 exists twice: MKT-12-a.md, MKT-12-b.md"
    var message: String {
        let files = fileNames.joined(separator: ", ")
        return fileNames.count == 2
            ? String(localized: "\(ticketID) exists twice: \(files)")
            : String(localized: "\(ticketID) exists \(fileNames.count) times: \(files)")
    }

    /// IDs that occur more than once outside the trash. A copy in the trash is allowed
    /// (see `Dependencies`), `done/` counts. Sorted by ID.
    static func find(in tickets: [Ticket]) -> [DuplicateTicketID] {
        Dictionary(grouping: tickets.filter { !$0.isInTrash }, by: \.ticketID)
            .filter { $0.value.count > 1 }
            .map { DuplicateTicketID(ticketID: $0.key, fileNames: $0.value.map(\.fileURL.lastPathComponent).sorted()) }
            .sorted { $0.ticketID.localizedStandardCompare($1.ticketID) == .orderedAscending }
    }
}
