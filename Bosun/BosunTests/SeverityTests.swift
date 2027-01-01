import Foundation
import Testing
@testable import Bosun

/// Severity values in German and English: Bosun reads both and writes in the repo's language.
struct SeverityTests {
    @Test(arguments: [("hoch", Severity.high), ("high", .high), ("Mittel", .medium), ("LOW", .low), ("idee", .idea), ("blocker", .blocker)])
    func readsBothLanguages(value: String, expected: Severity) {
        #expect(Severity(fileValue: value) == expected)
    }

    @Test func unknownValueIsNil() {
        #expect(Severity(fileValue: "urgent") == nil)
    }

    @Test func wordingFollowsTheMajority() {
        #expect(Severity.Wording.prevailing(in: ["high", "low", "mittel", "blocker"]) == .english)
        #expect(Severity.Wording.prevailing(in: ["hoch", "mittel", "high"]) == .german)
        #expect(Severity.Wording.prevailing(in: ["blocker", "urgent"]) == nil)
    }

    @MainActor
    @Test func changingSeverityKeepsTheLanguageOfTheFileAndCanBeUndone() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.root.write("backlog/X-5-e.md", "---\nid: X-5\ntitle: English\nstatus: open\nseverity: high\n---\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "X-5")
        let store = BoardStore()
        await store.open(repo.backlog)
        let ticket = try #require(store.tickets(withStatus: "open").first { $0.ticketID == "X-5" })

        await store.setSeverity(.low, for: ticket)
        #expect(try String(contentsOf: ticket.fileURL, encoding: .utf8).contains("severity: low\n"))
        await store.undoLastChange()
        #expect(try String(contentsOf: ticket.fileURL, encoding: .utf8).contains("severity: high\n"))
        #expect(store.newTicketDraft(status: nil).severityWording == .english)
    }
}

/// Which transitions apply without a `board.yml`.
struct DefaultSchemaTests {
    private let ticket = "---\nid: X-1\ntitle: T\nstatus: open\n---\n"

    @Test func withoutBoardFileEveryMoveIsAllowed() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", ticket)
        let schema = try BacklogScanner.scan(backlogURL: repo.url.appending(path: "backlog"), schema: .standard).schema
        #expect(schema == .standard)
        #expect(schema.transition(from: "open", to: "in-progress") != nil)
    }

    @Test(arguments: ["backlog", "docs/backlog"])
    func ticketCommandKeepsControlOfTheStatus(folder: String) throws {
        let repo = try TemporaryBacklog()
        try repo.write("\(folder)/X-1-a.md", ticket)
        try repo.write(".claude/commands/ticket.md", "Work ticket $1")
        let schema = try BacklogScanner.scan(backlogURL: repo.url.appending(path: folder), schema: .standard).schema
        #expect(schema == .commandDriven)
        #expect(schema.transition(from: "open", to: "in-progress") == nil)
    }
}

struct GitEnvironmentTests {
    @Test func addsHomebrewOnceAndSpeaksEnglish() {
        let environment = GitClient.environment(from: ["PATH": "/usr/bin:/usr/local/bin", "LANGUAGE": "de"])
        #expect(environment["PATH"] == "/usr/bin:/usr/local/bin:/opt/homebrew/bin")
        #expect(environment["LC_ALL"] == "en_US.UTF-8")
        #expect(environment["LANGUAGE"] == nil)
        #expect(environment["GIT_TERMINAL_PROMPT"] == "0")
    }

    @Test func doneDatesWorkForFileNamesWithUmlauts() throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.root.write("backlog/done/X-9-größe.md", "---\nid: X-9\nstatus: done\n---\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "done")
        let dates = DoneDates.fromGit(doneFolder: repo.backlog.appending(path: "done"))
        #expect(dates.keys.contains { $0.precomposedStringWithCanonicalMapping == "X-9-größe.md" })
    }
}
