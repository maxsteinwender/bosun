import Foundation

/// Search and filters on the board. An empty filter lets everything through.
nonisolated struct TicketFilter: Equatable, Sendable {
    /// Searches ID, title, severity ("High") and target, ignoring case and accents.
    /// With several words, all of them must occur.
    var text = ""
    var prefixes: Set<String> = []
    var targets: Set<String> = []
    var severities: Set<Severity> = []
    var onlyPlanFirst = false
    /// Only cards that are not done and not waiting for anything open.
    var onlyReady = false

    static let empty = TicketFilter()

    /// Number of filters selected in the menu, not counting the search text.
    var activeCount: Int {
        prefixes.count + targets.count + severities.count + (onlyPlanFirst ? 1 : 0) + (onlyReady ? 1 : 0)
    }

    var isActive: Bool {
        activeCount > 0 || !searchWords.isEmpty
    }

    func matches(_ ticket: Ticket) -> Bool {
        matches(ticket, dependencies: .none)
    }

    /// `dependencies` is only needed for the "Only ready" filter.
    func matches(_ ticket: Ticket, dependencies: Dependencies) -> Bool {
        if onlyReady, !dependencies.canStart(ticket) { return false }
        if !prefixes.isEmpty, !prefixes.contains(Self.prefix(of: ticket.ticketID)) { return false }
        if !targets.isEmpty, !targets.contains(ticket.target ?? "") { return false }
        if !severities.isEmpty, !(ticket.severity.map(severities.contains) ?? false) { return false }
        if onlyPlanFirst, !ticket.isPlanFirst { return false }
        let haystack = [ticket.ticketID, ticket.title, ticket.severity?.label ?? "", ticket.severityValue ?? "", ticket.target ?? ""].joined(separator: " ")
        return searchWords.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    /// Prefix of a ticket ID: everything before the last hyphen ("APP-44" → "APP"). IDs without a prefix like "001" have the empty prefix.
    static func prefix(of ticketID: String) -> String {
        if NewTicketDraft.isUnprefixedID(ticketID) { return "" }
        guard let dash = ticketID.lastIndex(of: "-") else { return ticketID }
        return String(ticketID[..<dash])
    }

    private var searchWords: [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
