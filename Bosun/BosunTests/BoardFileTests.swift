import Foundation
import Testing
@testable import Bosun

struct BoardFileTests {
    @Test func readsColumnsDoneTrashAndTransitions() throws {
        let schema = try BoardFile.parse("""
            columns:
              - { status: open, title: Offen, symbol: circle, color: green }
              - { status: parked, title: Auf Eis, symbol: snowflake, color: cyan, collapsed: true }
              - { status: done, title: Erledigt }
            done: { status: done, folder: done }
            trash: { folder: trash }
            transitions:
              - { from: open, to: parked }
              - { from: parked, to: open }
            """, fallback: .standard)

        #expect(schema.columns.map(\.id) == ["open", "parked", "done"])
        #expect(schema.column(forStatus: "parked").collapsed)
        #expect(schema.column(forStatus: "parked").color == "cyan")
        #expect(schema.column(forStatus: "done").symbol == "circle")   // default value
        #expect(schema.doneFolder == "done" && schema.trashFolder == "trash")
        #expect(schema.transition(from: "open", to: "parked") != nil)
        #expect(schema.transition(from: "open", to: "done") == nil)
        #expect(schema.ignoredFileNames.contains("README.md"))
    }

    @Test func anyAllowsEveryMoveBetweenKnownColumns() throws {
        let schema = try BoardFile.parse("""
            columns: [{ status: a }, { status: b }]
            transitions: any
            """, fallback: .standard)
        #expect(schema.transition(from: "a", to: "b") != nil)
        #expect(schema.transition(from: "b", to: "a") != nil)
        #expect(schema.transition(from: "a", to: "a") == nil)
        #expect(schema.transition(from: "a", to: "unbekannt") == nil)
    }

    @Test(arguments: [
        "columns: []",
        "transitions: any",
        "columns: [{ status: a }, { status: a }]",
        "columns: [{ status: a }]\ntransitions: [{ from: a, to: z }]",
        "columns: [{ status: a }]\ntransitions: alles",
        "columns: [unclosed",
    ])
    func rejectsBrokenFiles(text: String) {
        #expect(throws: (any Error).self) { try BoardFile.parse(text, fallback: .standard) }
    }

    @Test func scannerUsesBoardFileAndReportsBrokenOne() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: idee\n---\n")
        try folder.write("board.yml", "columns: [{ status: idee, title: Ideen }]\n")
        let good = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        #expect(good.schema.columns.map(\.title) == ["Ideen"])
        #expect(good.issues.isEmpty)

        try folder.write("board.yml", "columns: [kaputt\n")
        let broken = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        #expect(broken.schema == .standard)
        #expect(broken.issues.map(\.fileURL.lastPathComponent) == ["board.yml"])
    }

    @MainActor
    @Test func storeFollowsBoardFileLive() async throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: idee\n---\n")
        let store = BoardStore()
        await store.open(folder.url)
        #expect(store.visibleColumns.contains(BoardSchema.unknownColumn))

        try folder.write("board.yml", "columns: [{ status: idee, title: Ideen }]\n")
        let deadline = ContinuousClock.now + .seconds(5)
        while store.schema.columns.first?.title != "Ideen", ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(store.visibleColumns.map(\.title) == ["Ideen"])
    }
}
