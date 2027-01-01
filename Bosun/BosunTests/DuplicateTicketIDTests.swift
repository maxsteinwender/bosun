import Foundation
import Testing
@testable import Bosun

/// Duplicate ticket IDs, e.g. when Bosun and an automation assign the same number at the same time.
struct DuplicateTicketIDTests {
    private let backlog = URL(filePath: "/tmp/bosun-duplicates/backlog")

    private func ticket(_ id: String, _ fileName: String, folder: String? = nil, trash: Bool = false) -> Ticket {
        let url = (folder.map { backlog.appending(path: $0) } ?? backlog).appending(path: fileName)
        var ticket = Ticket(
            ticketID: id, title: id, status: "open", mode: nil, severity: nil, target: nil, source: nil, blockedBy: [],
            body: "", fileURL: url, isInDoneFolder: folder == "done",
            fingerprint: FileFingerprint(modificationDate: .now, size: 0, sha256: ""), parseWarning: nil
        )
        ticket.isInTrash = trash
        return ticket
    }

    @Test func findsIDsUsedTwice() {
        let found = DuplicateTicketID.find(in: [
            ticket("MKT-12", "MKT-12-team-portraits.md"),
            ticket("MKT-12", "MKT-12-newsletter-footer.md"),
            ticket("MKT-11", "MKT-11-hero.md"),
        ])
        #expect(found == [DuplicateTicketID(ticketID: "MKT-12", fileNames: ["MKT-12-newsletter-footer.md", "MKT-12-team-portraits.md"])])
        #expect(found.first?.message == "MKT-12 exists twice: MKT-12-newsletter-footer.md, MKT-12-team-portraits.md")
    }

    @Test func doneCountsTrashDoesNot() {
        let withDone = DuplicateTicketID.find(in: [ticket("APP-60", "APP-60-a.md"), ticket("APP-60", "APP-60-b.md", folder: "done")])
        #expect(withDone.map(\.ticketID) == ["APP-60"])
        let withTrash = DuplicateTicketID.find(in: [ticket("APP-60", "APP-60-a.md"), ticket("APP-60", "APP-60-a.md", folder: "trash", trash: true)])
        #expect(withTrash.isEmpty)
    }

    @Test func threeTimesAndSortedByID() {
        let found = DuplicateTicketID.find(in: [
            ticket("X-10", "X-10-a.md"), ticket("X-10", "X-10-b.md"), ticket("X-10", "X-10-c.md"),
            ticket("X-9", "X-9-a.md"), ticket("X-9", "X-9-b.md"),
        ])
        #expect(found.map(\.ticketID) == ["X-9", "X-10"])
        #expect(found.last?.message.hasPrefix("X-10 exists 3 times:") == true)
    }

    @MainActor
    @Test func scannedBacklogReportsDuplicates() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-3-from-chat.md", "---\nid: X-3\nstatus: open\n---\n")
        try folder.write("X-3-from-bosun.md", "---\nid: X-3\nstatus: open\n---\n")
        try folder.write("X-4-other.md", "---\nid: X-4\nstatus: open\n---\n")
        let result = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        let store = BoardStore(schema: .standard, backlogURL: folder.url, tickets: result.tickets)
        #expect(store.duplicateIDs.map(\.ticketID) == ["X-3"])
        // Both cards stay visible.
        #expect(store.tickets(withStatus: "open").count == 3)
    }
}
