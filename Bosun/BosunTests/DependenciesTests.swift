import Foundation
import Testing
@testable import Bosun

/// Dependencies from `blocked_by`.
@MainActor
struct DependenciesTests {
    private func ticket(_ id: String, _ status: String = "open", blockedBy: [String] = [], trashed: Bool = false) -> Ticket {
        var ticket = PreviewData.ticket(id, "Titel \(id)", status: status)
        ticket.blockedBy = blockedBy
        ticket.isInTrash = trashed
        return ticket
    }

    private func dependencies(_ tickets: [Ticket]) -> Dependencies {
        Dependencies(tickets: tickets) { $0.status == "done" }
    }

    @Test func statesOpenDoneTrashedUnknown() {
        let waiting = ticket("A-1", blockedBy: ["A-2", "A-3", "A-4", "X-9"])
        let deps = dependencies([waiting, ticket("A-2"), ticket("A-3", "done"), ticket("A-4", trashed: true)])
        #expect(deps.blockers(of: waiting).map(\.ticketID) == ["A-2", "A-3", "A-4", "X-9"])
        #expect(deps.blockers(of: waiting).map(\.state) == [.open, .done, .trashed, .unknown])
        #expect(deps.pendingBlockers(of: waiting).map(\.ticketID) == ["A-2", "X-9"])
        #expect(!deps.isReady(waiting))
        #expect(!deps.canStart(waiting))
    }

    @Test func readyWhenAllBlockersDoneOrTrashed() {
        let waiting = ticket("A-1", blockedBy: ["A-2", "A-3"])
        let deps = dependencies([waiting, ticket("A-2", "done"), ticket("A-3", trashed: true), ticket("A-5", "done")])
        #expect(deps.isReady(waiting))
        #expect(deps.canStart(waiting))
        // Done tickets can no longer start, even without dependencies.
        #expect(!deps.canStart(ticket("A-5", "done")))
    }

    @Test func oneTicketBlocksSeveralOnlyOpenWaitersCount() {
        let blocker = ticket("A-1")
        let deps = dependencies([
            blocker,
            ticket("A-10", blockedBy: ["A-1"]),
            ticket("A-2", blockedBy: ["A-1"]),
            ticket("A-3", "done", blockedBy: ["A-1"]),
            ticket("A-4", blockedBy: ["A-1"], trashed: true),
        ])
        #expect(deps.waiters(of: blocker).map(\.ticketID) == ["A-2", "A-10"])
    }

    @Test func cycleAndSelfReferenceDoNotLoop() {
        let a = ticket("A-1", blockedBy: ["A-2", "A-1", "A-2"])
        let b = ticket("A-2", blockedBy: ["A-1"])
        let deps = dependencies([a, b])
        #expect(deps.blockers(of: a).map(\.ticketID) == ["A-2"])
        #expect(deps.waiters(of: a).map(\.ticketID) == ["A-2"])
        #expect(deps.waiters(of: b).map(\.ticketID) == ["A-1"])
        #expect(!deps.canStart(a) && !deps.canStart(b))
    }

    @Test func duplicateIDPrefersTicketOutsideTrash() {
        let waiting = ticket("A-1", blockedBy: ["A-2"])
        let deps = dependencies([waiting, ticket("A-2", trashed: true), ticket("A-2")])
        #expect(deps.blockers(of: waiting).first?.state == .open)
    }

    @Test func filterOnlyReady() {
        let waiting = ticket("A-1", blockedBy: ["A-2"])
        let free = ticket("A-3")
        let deps = dependencies([waiting, ticket("A-2"), free])
        let filter = TicketFilter(onlyReady: true)
        #expect(filter.activeCount == 1)
        #expect(!filter.matches(waiting, dependencies: deps))
        #expect(filter.matches(free, dependencies: deps))
        #expect(TicketFilter().matches(waiting, dependencies: deps))
    }

    @Test func boardStoreComputesDependenciesFromItsTickets() {
        let store = BoardStore(schema: .standard, backlogURL: PreviewData.backlogURL, tickets: [
            ticket("A-1", blockedBy: ["A-2"]), ticket("A-2", "done"),
        ])
        #expect(store.dependencies.canStart(ticket("A-1", blockedBy: ["A-2"])))
    }
}
