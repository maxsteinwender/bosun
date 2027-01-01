import Foundation
import Testing
@testable import Bosun

struct NewTicketDraftTests {
    @Test func nextIDCountsAcrossFoldersAndKeepsWidth() {
        #expect(NewTicketDraft.nextID(prefix: "APP", existing: ["APP-44", "APP-63", "LIB-17", "APP-07"]) == "APP-64")
        #expect(NewTicketDraft.nextID(prefix: "BOS", existing: ["BOS-08", "BOS-09"]) == "BOS-10")
        #expect(NewTicketDraft.nextID(prefix: "PB", existing: ["PB-108", "PB-99"]) == "PB-109")
        #expect(NewTicketDraft.nextID(prefix: "NEW", existing: ["APP-44"]) == "NEW-01")
        #expect(NewTicketDraft.nextID(prefix: "AP", existing: ["APP-44"]) == "AP-01")   // different prefix
        #expect(NewTicketDraft.nextID(prefix: "X", existing: ["X-001"]) == "X-002")
    }

    @Test func slugFromTitle() {
        #expect(NewTicketDraft.slug(from: "Kasse – FAQ-Frage zu Rückgaben") == "kasse-faq-frage-zu-rueckgaben")
        #expect(NewTicketDraft.slug(from: "Größe: Café & Straße!") == "groesse-cafe-strasse")
        #expect(NewTicketDraft.slug(from: "one two three four five six") == "one-two-three-four-five")
        #expect(NewTicketDraft.slug(from: "   ") == "")
    }

    @Test func problems() {
        var draft = NewTicketDraft(prefix: "APP", title: "Title", slug: "titel")
        #expect(draft.problems.isEmpty)
        draft.prefix = "a1"
        #expect(draft.problems == ["Prefix: 1–6 uppercase letters (A–Z)"])
        draft = NewTicketDraft(prefix: "APP", title: " ", slug: "")
        #expect(draft.problems == ["Title is missing", "Slug is missing"])
    }
}

struct TicketTemplateTests {
    private static let templates = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/templates")
    private let draft = NewTicketDraft(
        prefix: "APP", title: "Kasse: FAQ zu Rückgaben", slug: "faq-returns", status: "open",
        severity: .high, mode: "direct", target: "shop.acme.com", source: "Max, 15.10.2026, Bosun"
    )

    @Test(arguments: ["acme-README.md", "simple-README.md"])
    func readsTemplateFromRealReadme(_ name: String) throws {
        let readme = try String(contentsOf: Self.templates.appending(path: name), encoding: .utf8)
        let template = try #require(TicketTemplate.parse(readme: readme))
        #expect(template.fieldOrder.prefix(3) == ["id", "title", "status"])
        #expect(template.sections.map(\.heading).contains("Akzeptanzkriterien"))
        #expect(template.sections.first { $0.heading == "Plan" }?.placeholder?.hasPrefix("_(leer") == true)
        #expect(template.sections.first { $0.heading == "Problem" }?.placeholder == nil)
        #expect(template.sections.first { $0.heading == "Entscheidung nötig" }?.isOptional == true)

        // Bosun reads the result again without a warning, with a quoted title.
        let text = template.render(draft, id: "APP-64")
        #expect(text.contains("title: \"Kasse: FAQ zu Rückgaben\""))
        #expect(text.contains("blocked_by: []"))
        guard case .ticket(let ticket) = Fixtures.parse(text: text, fileName: "APP-64-faq-returns.md") else {
            Issue.record("not readable: \(text)")
            return
        }
        #expect(ticket.ticketID == "APP-64")
        #expect(ticket.title == "Kasse: FAQ zu Rückgaben")
        #expect(ticket.severity == .high)
        #expect(ticket.parseWarning == nil)
        #expect(ticket.body.contains("## Problem"))
        #expect(!text.contains("Entscheidung nötig"))
    }

    @Test func readmeWithoutTemplateUsesStandardAndEmptyTargetIsLeftOut() {
        #expect(TicketTemplate.parse(readme: "# Nur Text\n```markdown\n# kein Frontmatter\n```\n") == nil)
        var bare = draft
        bare.target = ""
        let text = TicketTemplate.standard.render(bare, id: "APP-64")
        #expect(!text.contains("target:"))
        #expect(text.hasPrefix("---\nid: APP-64\n"))
    }
}

struct TicketCreatorTests {
    @Test func createsCommitsAndNeverOverwrites() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: true)
        try repo.root.write("backlog/done/X-7-old.md", "---\nid: X-7\nstatus: done\n---\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "done")
        let draft = NewTicketDraft(prefix: "X", title: "Neue Idee: testen", slug: "new-idea", status: "open", severity: .idea, mode: "direct")

        let outcome = try TicketCreator.create(draft, in: repo.backlog, schema: .standard)
        #expect(outcome.id == "X-08")
        #expect(outcome.fileURL.lastPathComponent == "X-08-new-idea.md")
        guard case .committed = outcome.git else {
            Issue.record("Expected: committed, got: \(outcome.git)")
            return
        }
        #expect(try repo.git("log", "-1", "--format=%s").trimmingCharacters(in: .whitespacesAndNewlines) == "X-08: new ticket (Bosun)")
        #expect(try repo.git("status", "--porcelain").isEmpty)
        let hidden = try FileManager.default.contentsOfDirectory(atPath: repo.backlog.path(percentEncoded: false)).filter { $0.hasPrefix(".") }
        #expect(hidden.isEmpty)   // no temp file left over

        // The second ticket gets the next number.
        #expect(try TicketCreator.create(draft, in: repo.backlog, schema: .standard).id == "X-09")
    }

    @Test func existingFileIsNeverOverwritten() throws {
        let folder = try TemporaryBacklog()
        // A file with the name the next number would get, but without a readable ID in front: collision.
        try folder.write("Y-01-same.md", "kein Ticket, darf nicht verschwinden")
        let draft = NewTicketDraft(prefix: "Y", title: "Gleich", slug: "same")
        // By file name Y-01 is taken, so Y-02 is chosen: no collision.
        #expect(try TicketCreator.create(draft, in: folder.url, schema: .standard).id == "Y-02")
        #expect(try String(contentsOf: folder.url.appending(path: "Y-01-same.md"), encoding: .utf8) == "kein Ticket, darf nicht verschwinden")
    }
}

@MainActor
struct StoreNewTicketTests {
    @Test func storeCreatesSelectsAndDoesNotReportItAsExternal() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let store = BoardStore()
        var external: [StatusChange] = []
        store.onExternalChanges = { external += $0 }
        await store.open(repo.backlog)
        #expect(store.knownPrefixes == ["X"])
        var draft = store.newTicketDraft(status: "blocked")
        #expect(draft.prefix == "X")
        #expect(draft.status == "blocked")
        draft.title = "Aus dem Board"
        draft.slug = "from-board"

        #expect(await store.createTicket(draft))
        #expect(store.notice?.text == "X-03 created · committed")
        #expect(store.tickets(in: BoardSchema.standard.column(forStatus: "blocked")).contains { $0.ticketID == "X-03" })
        #expect(store.requestedSelection == "X-03-from-board.md")
        try await Task.sleep(for: .milliseconds(400))
        await store.reload()
        #expect(external.isEmpty)
    }
}
