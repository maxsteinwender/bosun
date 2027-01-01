import Foundation
import Testing
@testable import Bosun

@MainActor
struct BoardStoreEditingTests {
    private let schema = BoardSchema.commandDriven

    private func openStore(_ repo: GitClientTests.TemporaryRepo) async -> BoardStore {
        let store = BoardStore(schema: .commandDriven)
        await store.open(repo.backlog)
        return store
    }

    @Test func reviewToDoneMovesFileCommitsAndUpdatesBoard() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "review")).first)

        await store.move(ticket, to: "done")

        #expect(store.notice?.kind == .success)
        #expect(store.tickets(in: schema.column(forStatus: "done")).map(\.ticketID) == ["X-1"])
        #expect(store.tickets(in: schema.column(forStatus: "review")).isEmpty)
        #expect(store.pendingTicketIDs.isEmpty)
        #expect(try repo.git("status", "--porcelain").isEmpty)
        #expect(FileManager.default.fileExists(atPath: repo.backlog.appending(path: "done/X-1-a.md").path(percentEncoded: false)))
    }

    @Test func disallowedMoveChangesNothing() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let blocked = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        let headBefore = try repo.git("rev-parse", "HEAD")

        #expect(store.transition(for: blocked, to: schema.column(forStatus: "done")) == nil)
        await store.move(blocked, to: "done")

        #expect(store.notice == nil)
        #expect(try repo.git("rev-parse", "HEAD") == headBefore)
    }

    @Test func conflictKeepsExternalChangeAndWarns() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let stale = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        try repo.root.write("backlog/X-2-b.md", "---\nid: X-2\nstatus: blocked\n---\nEntscheidung: Kunde sagt ja.\n")

        await store.move(stale, to: "open")

        #expect(store.notice?.kind == .warning)
        let text = try String(contentsOf: stale.fileURL, encoding: .utf8)
        #expect(text.contains("status: blocked"))
        #expect(text.contains("Kunde sagt ja"))
    }

    @Test func severityChangeIsCommitted() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)

        await store.setSeverity(.blocker, for: ticket)

        #expect(store.notice?.kind == .success)
        #expect(store.tickets(in: schema.column(forStatus: "blocked")).first?.severity == .blocker)
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-2: severity – → blocker (Bosun)"))
    }

    @Test func repoWithoutRemoteIsASuccess() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)

        await store.move(ticket, to: "open")

        #expect(store.notice?.kind == .success)
        #expect(store.notice?.text == "X-2 → Open · committed")
        #expect(store.tickets(in: schema.column(forStatus: "open")).map(\.ticketID) == ["X-2"])
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    // MARK: Undo

    @Test func undoMoveToDoneRestoresStatusAndFolder() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "review")).first)

        await store.move(ticket, to: "done")
        #expect(store.notice?.offersUndo == true)
        await store.undoLastChange()

        #expect(store.tickets(in: schema.column(forStatus: "review")).map(\.ticketID) == ["X-1"])
        #expect(store.tickets(in: schema.column(forStatus: "done")).isEmpty)
        #expect(FileManager.default.fileExists(atPath: repo.backlog.appending(path: "X-1-a.md").path(percentEncoded: false)))
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-1: status done → review (Bosun, undo)"))
        #expect(try repo.git("status", "--porcelain").isEmpty)
        #expect(store.lastChange == nil)
    }

    @Test func undoSeverity() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.root.write("backlog/X-2-b.md", "---\nid: X-2\nstatus: blocked\nseverity: niedrig\n---\n")
        try repo.git("commit", "-q", "-am", "severity")
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)

        await store.setSeverity(.blocker, for: ticket)
        await store.undoLastChange()

        #expect(store.tickets(in: schema.column(forStatus: "blocked")).first?.severity == .low)
    }

    @Test func undoAfterExternalChangeDoesNothing() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        await store.move(ticket, to: "open")

        try repo.root.write("backlog/X-2-b.md", "---\nid: X-2\nstatus: review\n---\n")
        await store.reload()
        let head = try repo.git("rev-parse", "HEAD")
        await store.undoLastChange()

        #expect(store.notice?.kind == .warning)
        #expect(try repo.git("rev-parse", "HEAD") == head)
    }

    @Test func severityWithoutPreviousValueIsNotUndoable() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let ticket = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)

        await store.setSeverity(.high, for: ticket)

        #expect(store.lastChange == nil)
        #expect(store.notice?.offersUndo == false)
    }
}
