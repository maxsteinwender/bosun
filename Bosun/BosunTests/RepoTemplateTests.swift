import Foundation
import Testing
@testable import Bosun

/// A new ticket follows the repo's template: exactly its fields, unknown fields with a default, heading.
struct RepoTemplateTests {
    static let templates = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/templates")

    static func template(_ name: String) throws -> TicketTemplate {
        let readme = try String(contentsOf: templates.appending(path: name), encoding: .utf8)
        return try #require(TicketTemplate.parse(readme: readme))
    }

    private var numberedDraft: NewTicketDraft {
        NewTicketDraft(prefix: "", title: "Avatar tauschen", slug: "avatar-swap", status: "idee", severity: .medium,
                       unprefixed: true, otherFields: ["owner": "Max", "reviewer": "offen", "repos": ""])
    }

    @Test func readsNumberedTemplate() throws {
        let numbered = try Self.template("numbered-README.md")
        #expect(numbered.fieldOrder == ["id", "title", "status", "severity", "owner", "reviewer", "repos"])
        #expect(numbered.otherFieldNames == ["owner", "reviewer", "repos"])
        #expect(numbered.fieldValues["reviewer"] == "offen")
        #expect(numbered.fieldValues["owner"] == nil)    // empty: value from the last ticket
        #expect(numbered.fieldValues["repos"] == nil)    // `[]` is not a default
        #expect(numbered.heading == "# {id}: {title}")
        #expect(numbered.listFieldNames == ["repos"])
        #expect(!numbered.has("mode"))
        #expect(!numbered.has("target"))
    }

    @Test func numberedTicketLooksHandWritten() throws {
        let text = try Self.template("numbered-README.md").render(numberedDraft, id: "003")
        #expect(text == """
            ---
            id: "003"
            title: Avatar tauschen
            status: idee
            severity: medium
            owner: Max
            reviewer: offen
            ---

            # 003: Avatar tauschen

            ## Warum

            ## User Story

            ## Umfang

            ## Nicht im Umfang

            ## Abnahmekriterien

            ## Plan
            _(leer, wird vor der Umsetzung im Plan Mode gefüllt)_

            """)
        guard case .ticket(let ticket) = Fixtures.parse(text: text, fileName: "003-avatar-swap.md") else {
            Issue.record("not readable: \(text)")
            return
        }
        #expect(ticket.ticketID == "003")
        #expect(ticket.parseWarning == nil)
        #expect(ticket.otherFields == ["owner": "Max", "reviewer": "offen"])
    }

    @Test func listValuesStayLists() throws {
        var draft = numberedDraft
        draft.otherFields["repos"] = "[workspace, deck]"
        draft.otherFields["owner"] = "Robin: Infra"
        let text = try Self.template("numbered-README.md").render(draft, id: "003")
        #expect(text.contains("\nrepos: [workspace, deck]\n"))
        #expect(text.contains("\nowner: \"Robin: Infra\"\n"))
        draft.otherFields["repos"] = "workspace, deck"
        #expect(try Self.template("numbered-README.md").render(draft, id: "003").contains("\nrepos: [workspace, deck]\n"))
    }

    /// Bosun and acme-website have all standard fields in their template: their tickets stay identical line by line.
    @Test(arguments: ["simple-README.md", "acme-README.md"])
    func prefixedReposAreUnchanged(_ name: String) throws {
        let draft = NewTicketDraft(
            prefix: "APP", title: "Kasse: FAQ zu Rückgaben", slug: "faq-returns", status: "open",
            severity: .high, mode: "direct", target: "shop.acme.com", source: "Max, 15.10.2026, Bosun"
        )
        let template = try Self.template(name)
        #expect(template.otherFieldNames.isEmpty)
        #expect(template.heading == nil)
        let text = template.render(draft, id: "APP-64")
        #expect(text.hasPrefix("""
            ---
            id: APP-64
            title: "Kasse: FAQ zu Rückgaben"
            status: open
            mode: direct
            severity: high
            target: shop.acme.com
            source: Max, 15.10.2026, Bosun
            blocked_by: []
            ---

            ## Problem
            """))
    }

    @Test func standardTemplateKeepsAllFields() {
        let draft = NewTicketDraft(prefix: "X", title: "T", slug: "t", status: "open", severity: .idea, mode: "direct", target: "", source: "Max")
        let text = TicketTemplate.standard.render(draft, id: "X-01")
        #expect(text.hasPrefix("---\nid: X-01\ntitle: T\nstatus: open\nmode: direct\nseverity: idea\nsource: Max\nblocked_by: []\n---\n"))
    }

    @Test func parserCollectsUnknownSimpleFields() {
        let fields = TicketParser.otherFields(in: """
            id: "002"
            title: Avatar
            status: todo
            owner: Max
            reviewer: "offen"
            repos: [docs]
            notes: |
              mehrzeilig
            """)
        #expect(fields == ["owner": "Max", "reviewer": "offen"])
    }
}

@MainActor
struct RepoTemplateStoreTests {
    @Test func numberedRepoOffersTemplateFieldsAndCreatesNumberedTicket() async throws {
        let numbered = try NumberedRepo()
        let readme = try String(contentsOf: RepoTemplateTests.templates.appending(path: "numbered-README.md"), encoding: .utf8)
        try numbered.repo.root.write("docs/tickets/README.md", readme)
        try numbered.repo.root.write("docs/tickets/002-ticket-002.md",
                                "---\nid: \"002\"\ntitle: Zwei\nstatus: todo\nseverity: mittel\nowner: Robin\nreviewer: Max\n---\n")
        try numbered.repo.git("add", "-A")
        try numbered.repo.git("commit", "-q", "-m", "README")

        let store = BoardStore()
        await store.open(numbered.tickets)
        #expect(store.ticketTemplate.otherFieldNames == ["owner", "reviewer", "repos"])
        #expect(store.knownValues(forField: "owner") == ["Max", "Robin"])

        var draft = store.newTicketDraft(status: nil)
        // reviewer from the template, owner from the most recently changed ticket (002, Robin).
        #expect(draft.otherFields == ["owner": "Robin", "reviewer": "offen", "repos": ""])
        draft.title = "Aus dem Board"
        draft.slug = "from-board"
        #expect(await store.createTicket(draft))
        #expect(store.notice?.text == "003 created · committed")

        let text = try String(contentsOf: numbered.tickets.appending(path: "003-from-board.md"), encoding: .utf8)
        #expect(text.hasPrefix("---\nid: \"003\"\ntitle: Aus dem Board\nstatus: idee\nseverity: mittel\nowner: Robin\nreviewer: offen\n---\n\n# 003: Aus dem Board\n\n## Warum\n"))
        #expect(!text.contains("mode:"))
        #expect(!text.contains("source:"))
        #expect(!text.contains("blocked_by"))
    }
}
