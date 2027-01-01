import Foundation
import Testing
@testable import Bosun

@MainActor
struct BoardStoreTests {
    @Test func groupsTicketsIntoColumnsAndSortsBySeverity() {
        let store = BoardStore(backlogURL: nil, tickets: [
            PreviewData.ticket("A-2", "zwei", status: "open", severity: .low),
            PreviewData.ticket("A-10", "zehn", status: "open", severity: .high),
            PreviewData.ticket("A-9", "neun", status: "open", severity: .high),
            PreviewData.ticket("A-1", "ohne", status: "open", severity: nil),
            PreviewData.ticket("B-1", "fertig", status: "done"),
        ])

        let open = store.tickets(in: BoardSchema.standard.column(forStatus: "open")).map(\.ticketID)
        #expect(open == ["A-9", "A-10", "A-2", "A-1"])
        #expect(store.tickets(in: BoardSchema.standard.column(forStatus: "done")).count == 1)
        #expect(store.ticketCount == 5)
    }

    @Test func unknownColumnOnlyAppearsWhenNeeded() {
        let normal = BoardStore(backlogURL: nil, tickets: [PreviewData.normal])
        #expect(!normal.visibleColumns.contains(BoardSchema.unknownColumn))

        let withTypo = BoardStore(backlogURL: nil, tickets: [PreviewData.ticket("X-1", "Tippfehler", status: "reveiw")])
        #expect(withTypo.visibleColumns.contains(BoardSchema.unknownColumn))
        #expect(withTypo.visibleColumns.last == BoardSchema.trashColumn)
    }

    @Test func findsTicketAgainAfterMoveToDoneFolder() {
        let moved = PreviewData.ticket("APP-44", "verschoben", status: "done")
        let store = BoardStore(backlogURL: nil, tickets: [moved])
        let oldID = PreviewData.backlogURL.appending(path: "APP-44-preview.md")

        #expect(store.ticket(withID: oldID)?.ticketID == "APP-44")
    }

    @Test func opensRealFixturesReadOnly() async {
        let store = BoardStore()
        await store.open(Fixtures.backlogURL)

        #expect(store.ticketCount == 4)
        #expect(store.issues.isEmpty)
        #expect(store.folderError == nil)
        #expect(store.tickets(in: BoardSchema.standard.column(forStatus: "done")).count == 3)
    }

    @Test func missingFolderShowsError() async {
        let store = BoardStore()
        await store.open(URL(filePath: "/tmp/bosun-missing-\(UUID().uuidString)"))
        #expect(store.folderError != nil)
        #expect(store.ticketCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func updatesLiveWhenFilesChange() async throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\ntitle: Eins\nstatus: open\n---\n")

        let store = BoardStore()
        await store.open(folder.url)
        #expect(store.ticketCount == 1)

        // A new file, the way Claude Code would create it.
        try folder.write("X-2-b.md", "---\nid: X-2\ntitle: Zwei\nstatus: review\n---\n")
        try await waitUntil { store.ticketCount == 2 }
        #expect(store.tickets(in: BoardSchema.standard.column(forStatus: "review")).map(\.ticketID) == ["X-2"])

        // Change the status and move to done/.
        try folder.write("X-1-a.md", "---\nid: X-1\ntitle: Eins\nstatus: done\n---\n")
        try FileManager.default.createDirectory(at: folder.url.appending(path: "done"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder.url.appending(path: "X-1-a.md"), to: folder.url.appending(path: "done/X-1-a.md"))
        try await waitUntil { store.tickets(in: BoardSchema.standard.column(forStatus: "done")).count == 1 }

        // Delete.
        try FileManager.default.removeItem(at: folder.url.appending(path: "X-2-b.md"))
        try await waitUntil { store.ticketCount == 1 }
    }

    /// Waits at most `timeout` until the condition is true.
    private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Condition not met after \(timeout)")
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
