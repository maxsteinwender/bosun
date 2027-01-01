import Foundation

/// Who is waiting for whom, based on `blocked_by`. Computed once after each scan.
nonisolated struct Dependencies: Equatable, Sendable {
    /// State of a ticket that another one is waiting for.
    enum State: Equatable, Sendable {
        /// Exists and is not done: the waiting ticket still has to wait.
        case open
        case done
        /// Is in the trash. No longer blocks.
        case trashed
        /// The ID doesn't occur in this backlog (typo or another repo).
        case unknown
    }

    struct Link: Equatable, Sendable, Identifiable {
        let ticketID: String
        let state: State
        /// The corresponding ticket, if it is in the backlog.
        let ticket: Ticket?
        var id: String { ticketID }
    }

    private var ticketsByID: [String: Ticket] = [:]
    private var blockersByID: [String: [Link]] = [:]
    private var waitersByID: [String: [Link]] = [:]
    /// Open and not waiting for anything open: can start now.
    private var readyIDs: Set<String> = []

    static let none = Dependencies()

    init() {}

    /// `isDone` decides what counts as done (status from the schema or the `done/` folder).
    init(tickets: [Ticket], isDone: (Ticket) -> Bool) {
        // If an ID exists twice (e.g. a copy in the trash), the one outside the trash counts.
        for ticket in tickets where ticketsByID[ticket.ticketID].map({ $0.isInTrash }) ?? true {
            ticketsByID[ticket.ticketID] = ticket
        }
        func state(of ticket: Ticket?) -> State {
            guard let ticket else { return .unknown }
            if ticket.isInTrash { return .trashed }
            return isDone(ticket) ? .done : .open
        }
        for ticket in ticketsByID.values where !ticket.blockedBy.isEmpty {
            var seen = Set<String>()
            let ids = ticket.blockedBy.map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0 != ticket.ticketID && seen.insert($0).inserted }
            blockersByID[ticket.ticketID] = ids.map { id in
                let blocker = ticketsByID[id]
                return Link(ticketID: id, state: state(of: blocker), ticket: blocker)
            }
            // Reverse direction only for tickets that are still open: done ones aren't waiting for anything.
            guard state(of: ticket) == .open else { continue }
            for id in ids {
                waitersByID[id, default: []].append(Link(ticketID: ticket.ticketID, state: .open, ticket: ticket))
            }
        }
        readyIDs = Set(ticketsByID.values.filter { ticket in
            state(of: ticket) == .open && (blockersByID[ticket.ticketID] ?? []).allSatisfy { $0.state == .done || $0.state == .trashed }
        }.map(\.ticketID))
        for key in waitersByID.keys {
            waitersByID[key]?.sort { $0.ticketID.localizedStandardCompare($1.ticketID) == .orderedAscending }
        }
    }

    /// What this ticket is waiting for, in the order of `blocked_by`.
    func blockers(of ticket: Ticket) -> [Link] {
        blockersByID[ticket.ticketID] ?? []
    }

    /// Only those that are not done yet, or unknown.
    func pendingBlockers(of ticket: Ticket) -> [Link] {
        blockers(of: ticket).filter { $0.state == .open || $0.state == .unknown }
    }

    /// Open tickets that are waiting for this one.
    func waiters(of ticket: Ticket) -> [Link] {
        waitersByID[ticket.ticketID] ?? []
    }

    /// No longer waiting for anything open or unknown.
    func isReady(_ ticket: Ticket) -> Bool {
        pendingBlockers(of: ticket).isEmpty
    }

    /// Not done and no longer waiting for anything: for the "Only ready" filter.
    func canStart(_ ticket: Ticket) -> Bool {
        readyIDs.contains(ticket.ticketID)
    }

    /// A ticket by its ID, e.g. for a click in the detail view.
    func ticket(withTicketID id: String) -> Ticket? {
        ticketsByID[id]
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.blockersByID == rhs.blockersByID && lhs.waitersByID == rhs.waitersByID
    }
}
