import Foundation
import Testing
@testable import Bosun

struct DoneDatesTests {
    private func date(_ iso: String) throws -> Date {
        try Date(iso, strategy: .iso8601)
    }

    @Test func parsesNewestEntryPerFile() throws {
        let output = """
            @2026-10-14T10:00:00+02:00

            backlog/done/A-2-b.md

            @2026-10-10T09:00:00+02:00

            backlog/done/A-1-a.md
            backlog/done/A-2-b.md
            """
        let dates = DoneDates.parse(output)
        #expect(dates["A-1-a.md"] == (try date("2026-10-10T09:00:00+02:00")))
        #expect(dates["A-2-b.md"] == (try date("2026-10-14T10:00:00+02:00")))
    }

    @Test func readsMoveDateFromGitHistory() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write("backlog/done/.keep", "")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "done folder")
        try repo.git("mv", "backlog/X-1-a.md", "backlog/done/X-1-a.md")
        try repo.git("commit", "-q", "--date=2026-10-12T15:30:00+02:00", "-m", "X-1 done")

        let tickets = try BacklogScanner.scan(backlogURL: repo.backlog, schema: .standard).tickets
        let done = try #require(tickets.first { $0.ticketID == "X-1" })
        #expect(done.doneDate == (try date("2026-10-12T15:30:00+02:00")))
        #expect(done.doneDateFromGit)
        #expect(tickets.first { $0.ticketID == "X-2" }?.doneDate == nil)
    }

    @Test func fallsBackToFileDateWithoutGit() throws {
        let folder = try TemporaryBacklog()
        try folder.write("done/X-1-a.md", "---\nid: X-1\nstatus: done\n---\n")

        let ticket = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)
        #expect(ticket.doneDate == ticket.fingerprint.modificationDate)
        #expect(!ticket.doneDateFromGit)
    }

    @Test func uncommittedMoveUsesFileDate() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try FileManager.default.createDirectory(at: repo.backlog.appending(path: "done"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: repo.backlog.appending(path: "X-1-a.md"), to: repo.backlog.appending(path: "done/X-1-a.md"))

        let ticket = try #require(try BacklogScanner.scan(backlogURL: repo.backlog, schema: .standard).tickets.first { $0.ticketID == "X-1" })
        #expect(ticket.doneDate != nil)
        #expect(!ticket.doneDateFromGit)
    }

    @Test(arguments: [
        (DoneWindow.week, 6.9, true),
        (DoneWindow.week, 7.1, false),
        (DoneWindow.month, 29.9, true),
        (DoneWindow.month, 30.1, false),
        (DoneWindow.all, 400.0, true),
    ])
    func windowBoundaries(window: DoneWindow, daysAgo: Double, included: Bool) {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let date = now.addingTimeInterval(-daysAgo * 24 * 60 * 60)
        #expect(window.includes(date, now: now) == included)
    }

    @Test func ticketsWithoutDateStayVisible() {
        #expect(DoneWindow.week.includes(nil))
    }

    @MainActor
    @Test func storeSortsDoneByDateAndFilters() {
        let store = BoardStore(backlogURL: nil, tickets: [
            PreviewData.ticket("A-1", "alt", status: "done", doneDaysAgo: 20),
            PreviewData.ticket("A-2", "neu", status: "done", doneDaysAgo: 1),
            PreviewData.ticket("A-3", "mittel", status: "done", doneDaysAgo: 5),
        ])

        #expect(store.tickets(in: BoardSchema.standard.column(forStatus: "done")).map(\.ticketID) == ["A-2", "A-3", "A-1"])
        #expect(store.doneTickets(in: .week).map(\.ticketID) == ["A-2", "A-3"])
        #expect(store.doneTickets(in: .month).count == 3)
    }
}
