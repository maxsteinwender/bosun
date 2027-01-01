import Foundation
import Testing
@testable import Bosun

/// End to end against a copy of a real repo. Runs only when `BOSUN_E2E_REPO` is set:
///
///     TEST_RUNNER_BOSUN_E2E_REPO=/path/to/copy xcodebuild test -only-testing:BosunTests/EndToEndTests …
///
/// The copy needs `backlog/` and a remote. Never point it at the original.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["BOSUN_E2E_REPO"] != nil), .serialized)
struct EndToEndTests {
    private let schema = BoardSchema.commandDriven
    private var repo: URL { URL(filePath: ProcessInfo.processInfo.environment["BOSUN_E2E_REPO"] ?? "/nonexistent") }

    private func git(_ arguments: String...) throws -> String {
        try GitClient.run(arguments, in: repo).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Checks that the last commit changed exactly one line in exactly one file (a move counts too).
    private func expectOneLineCommit(message: String) async throws {
        // The push happens in the background: wait for the queue first.
        await PushQueue.shared.flushAll(timeout: .seconds(20))
        #expect(try git("log", "-1", "--format=%s") == message)
        let numstat = try git("show", "--numstat", "--format=", "-M", "HEAD")
        #expect(numstat.components(separatedBy: "\n").count == 1, "\(numstat)")
        #expect(numstat.hasPrefix("1\t1\t"), "\(numstat)")
        #expect(try git("status", "--porcelain", "--", "backlog/").isEmpty)
        #expect(try git("rev-parse", "HEAD") == git("rev-parse", "@{u}"), "Commit not pushed")
    }

    @Test func allowedTransitionsSeverityAndConflictOnRealData() async throws {
        let store = BoardStore()
        await store.open(repo.appending(path: "backlog"))
        let total = store.ticketCount
        #expect(total > 100)

        // blocked → open
        let blocked = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        // The card only waits for writing, commit and reload, not for the push.
        let moveTime = await ContinuousClock().measure { await store.move(blocked, to: "open") }
        // Optional for measurements: `TEST_RUNNER_BOSUN_TIMING_FILE=<path>` writes the duration to a file.
        if let path = ProcessInfo.processInfo.environment["BOSUN_TIMING_FILE"] {
            try "move until the card is free: \(moveTime)\n".write(toFile: path, atomically: true, encoding: .utf8)
        }
        #expect(moveTime < .seconds(1), "move took \(moveTime)")
        #expect(store.notice?.kind == .success, "\(store.notice?.text ?? "")")
        try await expectOneLineCommit(message: "\(blocked.ticketID): status blocked → open (Bosun)")

        // review → done (the file moves to done/). Only if the repo currently has a ticket in review.
        if let review = store.tickets(in: schema.column(forStatus: "review")).first {
            await store.move(review, to: "done")
            #expect(store.notice?.kind == .success, "\(store.notice?.text ?? "")")
            try await expectOneLineCommit(message: "\(review.ticketID): status review → done (Bosun)")
            #expect(store.tickets(in: schema.column(forStatus: "done")).contains { $0.ticketID == review.ticketID && $0.isInDoneFolder })
        }

        // Severity
        let open = try #require(store.tickets(in: schema.column(forStatus: "open")).first { $0.severity != .blocker })
        await store.setSeverity(.blocker, for: open)
        try await expectOneLineCommit(message: "\(open.ticketID): severity \(open.severityValue ?? "–") → blocker (Bosun)")

        // Undo: taking back the completion from above is no longer possible (the last change is the severity),
        // so take back the severity.
        if let previous = open.severityValue {
            await store.undoLastChange()
            try await expectOneLineCommit(message: "\(open.ticketID): severity blocker → \(previous) (Bosun, undo)")
        }

        // Park and back
        if let toPark = store.tickets(in: schema.column(forStatus: "open")).first {
            await store.move(toPark, to: "parked")
            try await expectOneLineCommit(message: "\(toPark.ticketID): status open → parked (Bosun)")
        }

        // Trash and undo: a pure move, content unchanged
        if let toTrash = store.tickets(in: schema.column(forStatus: "open")).first {
            await store.moveToTrash(toTrash)
            #expect(try git("log", "-1", "--format=%s") == "\(toTrash.ticketID): moved to trash (Bosun)")
            #expect(try git("show", "--numstat", "--format=", "-M", "HEAD").hasPrefix("0\t0\t"))
            await store.undoLastChange()
            #expect(store.tickets(in: BoardSchema.trashColumn).isEmpty)
            #expect(try git("status", "--porcelain", "--", "backlog/").isEmpty)
        }

        // Not allowed: blocked → done changes nothing. Without a `/ticket` command every move is allowed.
        let head = try git("rev-parse", "HEAD")
        if let another = store.tickets(in: schema.column(forStatus: "blocked")).first,
           store.schema.transition(from: "blocked", to: "done") == nil {
            await store.move(another, to: "done")
            #expect(try git("rev-parse", "HEAD") == head)
        }

        // Conflict: change the file externally, then write with the old state
        let stale = try #require(store.tickets(in: schema.column(forStatus: "blocked")).first)
        let original = try String(contentsOf: stale.fileURL, encoding: .utf8)
        try (original + "\nExtern ergänzt.\n").write(to: stale.fileURL, atomically: true, encoding: .utf8)
        await store.move(stale, to: "open")
        #expect(store.notice?.kind == .warning)
        let after = try String(contentsOf: stale.fileURL, encoding: .utf8)
        #expect(after.contains("Extern ergänzt.") && after.contains("status: blocked"))
        #expect(try git("rev-parse", "HEAD") == head)

        #expect(store.ticketCount == total)

        // New ticket: next number, format from README §7, one commit, pushed
        let ansIDs = store.ticketsByColumn.values.joined().map(\.ticketID).filter { $0.hasPrefix("APP-") }
        var draft = store.newTicketDraft(status: "open")
        draft.prefix = "APP"
        draft.title = "E2E: neues Ticket aus Bosun"
        draft.slug = "e2e-new-ticket"
        draft.target = "shop.acme.com"
        #expect(await store.createTicket(draft))
        let expectedID = NewTicketDraft.nextID(prefix: "APP", existing: ansIDs)
        let created = try #require(store.ticketsByColumn.values.joined().first { $0.ticketID == expectedID })
        #expect(created.fileURL.lastPathComponent == "\(expectedID)-e2e-new-ticket.md")
        #expect(created.title == "E2E: neues Ticket aus Bosun")
        #expect(created.target == "shop.acme.com")
        #expect(created.parseWarning == nil)
        let text = try String(contentsOf: created.fileURL, encoding: .utf8)
        #expect(text.contains("## Nicht in Scope"))
        #expect(!text.contains("Entscheidung nötig"))   // optional, stays out
        #expect(text.contains("_(leer, Agent füllt bei mode: plan-first)_"))
        #expect(try git("log", "-1", "--format=%s") == "\(expectedID): new ticket (Bosun)")
        #expect(try git("show", "--name-status", "--format=", "HEAD") == "A\tbacklog/\(expectedID)-e2e-new-ticket.md")
        // The conflict step above deliberately leaves a foreign change behind, so check only the new file.
        #expect(try git("status", "--porcelain", "--", "backlog/\(expectedID)-e2e-new-ticket.md").isEmpty)
        await PushQueue.shared.flushAll(timeout: .seconds(20))
        #expect(try git("rev-parse", "HEAD") == git("rev-parse", "@{u}"), "Commit not pushed")
        #expect(store.ticketCount == total + 1)
    }
}
