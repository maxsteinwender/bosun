import Foundation
import Testing
@testable import Bosun

@MainActor
struct StatusChangeTests {
    private let schema = BoardSchema.standard

    private func ticket(_ id: String, _ status: String, inTrash: Bool = false) -> Ticket {
        var ticket = PreviewData.ticket(id, "Titel \(id)", status: status)
        ticket.isInTrash = inTrash
        return ticket
    }

    @Test func reportsStatusChange() {
        let changes = StatusChange.diff(old: [ticket("X-1", "in-progress")], new: [ticket("X-1", "review")], schema: schema)
        #expect(changes.count == 1)
        #expect(changes.first?.from == "in-progress")
        #expect(changes.first?.to == "review")
        #expect(changes.first?.summary == "X-1: In Progress → Review")
    }

    @Test func unchangedTicketsAreQuiet() {
        let tickets = [ticket("X-1", "open"), ticket("X-2", "blocked")]
        #expect(StatusChange.diff(old: tickets, new: tickets, schema: schema).isEmpty)
    }

    @Test func newTicketIsReportedDeletedIsNot() {
        let changes = StatusChange.diff(old: [ticket("X-1", "open")], new: [ticket("X-2", "open")], schema: schema)
        #expect(changes.map(\.ticketID) == ["X-2"])
        #expect(changes.first?.from == nil)
        #expect(changes.first?.summary == "X-2: new in Open")
    }

    @Test func trashCountsAsChange() {
        let changes = StatusChange.diff(old: [ticket("X-1", "open")], new: [ticket("X-1", "open", inTrash: true)], schema: schema)
        #expect(changes.first?.to == BoardSchema.trashColumn.id)
        #expect(changes.first?.toTitle == "Trash")
    }

    @Test func ignoredFilesAreSkipped() {
        let new = ticket("X-1", "review")
        let changes = StatusChange.diff(
            old: [ticket("X-1", "open")], new: [new], schema: schema, ignoring: [new.fileURL.lastPathComponent]
        )
        #expect(changes.isEmpty)
    }

    @Test func severityChangeIsNoStatusChange() {
        var after = ticket("X-1", "open")
        after.severity = .blocker
        #expect(StatusChange.diff(old: [ticket("X-1", "open")], new: [after], schema: schema).isEmpty)
    }
}

@MainActor
struct ExternalChangeTests {
    private let schema = BoardSchema.standard

    @Test(.timeLimit(.minutes(1)))
    func externalChangeIsReportedButNotFirstLoad() async throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\ntitle: Eins\nstatus: in-progress\n---\n")
        let store = BoardStore()
        var received: [StatusChange] = []
        store.onExternalChanges = { received += $0 }

        await store.open(folder.url)
        #expect(received.isEmpty)

        // This is how Claude Code would change the status.
        try folder.write("X-1-a.md", "---\nid: X-1\ntitle: Eins\nstatus: review\n---\n")
        await store.reload()
        #expect(received.map(\.summary) == ["X-1: In Progress → Review"])
    }

    @Test func ownChangesAreNotReported() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = BoardStore()
        var received: [StatusChange] = []
        store.onExternalChanges = { received += $0 }
        await store.open(repo.backlog)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "review")).first)

        await store.move(ticket, to: "done")
        await store.undoLastChange()
        // Some time for late events from the folder watcher.
        try await Task.sleep(for: .milliseconds(400))
        await store.reload()

        #expect(store.tickets(in: schema.column(forStatus: "review")).count == 1)
        #expect(received.isEmpty)
    }

    @Test func projectListMergesChangesThatComeQuickly() {
        let list = PreviewData.projectList
        let path = PreviewData.backlogURL.path(percentEncoded: false)
        let start = Date.now
        let one = PreviewData.changeAlert(count: 1).changes
        list.receive(one, fromProject: path, now: start)
        let firstID = list.changeAlert?.id
        list.receive(one, fromProject: path, now: start.addingTimeInterval(1))
        #expect(list.changeAlert?.changes.count == 2)
        #expect(list.changeAlert?.id == firstID)

        list.receive(one, fromProject: path, now: start.addingTimeInterval(5))
        #expect(list.changeAlert?.changes.count == 1)
        #expect(list.changeAlert?.id != firstID)
        #expect(list.changeAlert?.changes.first?.projectPath == path)
    }

    @Test func revealSelectsProjectAndCard() {
        let list = PreviewData.projectList
        let other = list.projects[1]
        list.reveal(projectPath: other.path, fileName: "BOS-02-preview.md")
        #expect(list.selectedPath == other.path)
        #expect(list.store(for: other)?.requestedSelection == "BOS-02-preview.md")
    }
}
