import Foundation
import Testing
@testable import Bosun

struct TicketWriterTests {
    private func loadTicket(_ name: String, in folder: TemporaryBacklog) throws -> Ticket {
        let result = try BacklogScanner.scan(backlogURL: folder.url, schema: .commandDriven)
        return try #require(result.tickets.first { $0.fileURL.lastPathComponent == name })
    }

    private func read(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    @Test func writesStatusInPlace() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: blocked\n---\n\n## Problem\nText\n")
        let ticket = try loadTicket("X-1-a.md", in: folder)

        let url = try TicketWriter.write(field: "status", value: "open", to: ticket)

        #expect(url == ticket.fileURL)
        #expect(try read(url) == "---\nid: X-1\nstatus: open\n---\n\n## Problem\nText\n")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: folder.url.path(percentEncoded: false))
        #expect(leftovers == ["X-1-a.md"])
    }

    @Test func refusesWhenFileChangedSinceLoading() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\n")
        let ticket = try loadTicket("X-1-a.md", in: folder)
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\nClaude hat etwas ergänzt.\n")

        #expect(throws: TicketWriter.WriteError.changedOnDisk(ticketID: "X-1")) {
            try TicketWriter.write(field: "status", value: "done", to: ticket)
        }
        #expect(try read(ticket.fileURL).contains("Claude hat etwas ergänzt."))
        #expect(try read(ticket.fileURL).contains("status: review"))
    }

    @Test func movesToDoneFolderAndBack() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\nBody\n")
        let schema = BoardSchema.commandDriven

        let ticket = try loadTicket("X-1-a.md", in: folder)
        let doneFolder = schema.destinationFolder(forStatus: "done", ticket: ticket, backlogURL: folder.url)
        let doneURL = try TicketWriter.write(field: "status", value: "done", to: ticket, moveTo: doneFolder)

        #expect(doneURL.deletingLastPathComponent().lastPathComponent == "done")
        #expect(!FileManager.default.fileExists(atPath: ticket.fileURL.path(percentEncoded: false)))
        #expect(try read(doneURL) == "---\nid: X-1\nstatus: done\n---\nBody\n")

        let doneTicket = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: schema).tickets.first)
        #expect(doneTicket.isInDoneFolder)
        let backFolder = schema.destinationFolder(forStatus: "review", ticket: doneTicket, backlogURL: folder.url)
        let backURL = try TicketWriter.write(field: "status", value: "review", to: doneTicket, moveTo: backFolder)
        #expect(backURL.deletingLastPathComponent().standardizedFileURL == folder.url.standardizedFileURL)
    }

    @Test func refusesWhenDestinationExistsAndChangesNothing() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\n")
        try folder.write("done/X-1-a.md", "---\nid: X-1\nstatus: done\n---\nalte Kopie\n")
        let ticket = try loadTicket("X-1-a.md", in: folder)

        #expect(throws: TicketWriter.WriteError.destinationExists(fileName: "X-1-a.md")) {
            try TicketWriter.write(field: "status", value: "done", to: ticket, moveTo: folder.url.appending(path: "done"))
        }
        #expect(try read(ticket.fileURL) == "---\nid: X-1\nstatus: review\n---\n")
    }

    @MainActor
    @Test func destinationOnlyChangesWhenCrossingDone() throws {
        let schema = BoardSchema.commandDriven
        let base = PreviewData.backlogURL
        let active = PreviewData.ticket("A-1", "aktiv", status: "review")
        let done = PreviewData.ticket("A-2", "fertig", status: "done")

        #expect(schema.destinationFolder(forStatus: "open", ticket: active, backlogURL: base) == nil)
        #expect(schema.destinationFolder(forStatus: "done", ticket: active, backlogURL: base)?.lastPathComponent == "done")
        #expect(schema.destinationFolder(forStatus: "review", ticket: done, backlogURL: base) == base)
    }

    @Test func commandDrivenSchemaAllowsOnlyHumanGestures() {
        let schema = BoardSchema.commandDriven
        let allowed = Set(schema.columns.flatMap { from in
            schema.columns.compactMap { to in schema.transition(from: from.id, to: to.id).map { "\($0.from)→\($0.to)" } }
        })
        #expect(allowed == [
            "blocked→open", "in-progress→open", "review→done",
            "open→parked", "blocked→parked", "planned→parked", "parked→open",
        ])
    }
}
