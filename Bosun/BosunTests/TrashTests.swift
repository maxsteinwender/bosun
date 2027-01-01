import Foundation
import Testing
@testable import Bosun

/// Parked and trash.
@MainActor
struct TrashTests {
    private let schema = BoardSchema.standard

    @Test func scannerReadsTrashFolder() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: open\n---\n")
        try folder.write("trash/X-2-b.md", "---\nid: X-2\nstatus: open\n---\n")

        let tickets = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets
        #expect(tickets.first { $0.ticketID == "X-2" }?.isInTrash == true)
        #expect(tickets.first { $0.ticketID == "X-1" }?.isInTrash == false)

        let store = BoardStore(backlogURL: folder.url, tickets: tickets)
        #expect(store.tickets(in: BoardSchema.trashColumn).map(\.ticketID) == ["X-2"])
        #expect(store.tickets(in: schema.column(forStatus: "open")).map(\.ticketID) == ["X-1"])
    }

    @Test func parkAndUnpark() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = BoardStore()
        await store.open(repo.backlog)
        let blocked = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)

        await store.move(blocked, to: "parked")
        let parked = try #require(store.tickets(in: schema.column(forStatus: "parked")).first)
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-2: status blocked → parked (Bosun)"))

        await store.move(parked, to: "open")
        #expect(store.tickets(in: schema.column(forStatus: "open")).map(\.ticketID) == ["X-2"])
    }

    @Test func trashRestoreAndUndo() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = BoardStore()
        await store.open(repo.backlog)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        let original = try String(contentsOf: ticket.fileURL, encoding: .utf8)

        await store.moveToTrash(ticket)
        let trashed = try #require(store.tickets(in: BoardSchema.trashColumn).first)
        #expect(trashed.fileURL.deletingLastPathComponent().lastPathComponent == "trash")
        #expect(try String(contentsOf: trashed.fileURL, encoding: .utf8) == original)   // content unchanged
        let changes = try repo.git("show", "--name-status", "--format=", "-M", "HEAD")
        #expect(changes.contains("backlog/trash/X-2-b.md"))
        #expect(try repo.git("status", "--porcelain").isEmpty)

        await store.undoLastChange()
        #expect(store.tickets(in: BoardSchema.trashColumn).isEmpty)
        #expect(store.tickets(in: schema.column(forStatus: "blocked")).map(\.ticketID) == ["X-2"])

        let again = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        await store.moveToTrash(again)
        let inTrash = try #require(store.tickets(in: BoardSchema.trashColumn).first)
        await store.restoreFromTrash(inTrash)
        #expect(store.tickets(in: schema.column(forStatus: "blocked")).map(\.ticketID) == ["X-2"])
        #expect(try repo.git("log", "-1", "--format=%s").contains("restored from trash"))
    }

    @Test func doneTicketGoesBackToDoneFolder() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.root.write("backlog/trash/X-3-c.md", "---\nid: X-3\nstatus: done\n---\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "trash")
        let store = BoardStore()
        await store.open(repo.backlog)
        let trashed = try #require(store.tickets(in: BoardSchema.trashColumn).first)

        await store.restoreFromTrash(trashed)
        #expect(FileManager.default.fileExists(atPath: repo.backlog.appending(path: "done/X-3-c.md").path(percentEncoded: false)))
    }
}
