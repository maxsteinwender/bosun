import Testing
@testable import Bosun

struct TicketParserTests {
    // MARK: Real tickets from acme-website

    @Test func readsActiveTicket() throws {
        let ticket = try #require(try Fixtures.parse("APP-44-checkout-faq-addresses.md").ticket)
        #expect(ticket.ticketID == "APP-44")
        #expect(ticket.title == "Kasse – FAQ-Frage zu mehreren Lieferadressen")
        #expect(ticket.status == "blocked")
        #expect(ticket.mode == "direct")
        #expect(ticket.severity == .low)
        #expect(ticket.target == "shop.acme.com")
        #expect(ticket.blockedBy.isEmpty)
        #expect(ticket.isInDoneFolder == false)
        #expect(ticket.parseWarning == nil)
        #expect(ticket.body.hasPrefix("## Problem"))
    }

    @Test func readsDoneTicketWithBlockedBy() throws {
        let ticket = try #require(try Fixtures.parse("done/APP-53-home-quote-founder.md").ticket)
        #expect(ticket.status == "done")
        #expect(ticket.isInDoneFolder)
        #expect(ticket.blockedBy == ["APP-52"])
        #expect(ticket.parseWarning == nil)
    }

    @Test func fallsBackWhenTitleHasUnquotedColon() throws {
        let ticket = try #require(try Fixtures.parse("done/APP-49-footer-social-faq-scrapable.md").ticket)
        #expect(ticket.title == "Footer: Social-Media-Icons; FAQ-Antworten im geschlossenen Zustand im HTML")
        #expect(ticket.severity == .medium)
        #expect(ticket.status == "done")
        #expect(ticket.parseWarning != nil)
    }

    @Test func fallsBackWhenSourceHasUnquotedColon() throws {
        let ticket = try #require(try Fixtures.parse("done/APP-52-home-redesign.md").ticket)
        #expect(ticket.mode == "plan-first")
        #expect(ticket.source?.contains("Runde 2: Brand Light") == true)
        #expect(ticket.parseWarning != nil)
    }

    // MARK: Made-up edge cases

    @Test func quotedColonIsValidYAML() throws {
        let ticket = try #require(Fixtures.parse(text: "---\nid: X-1\ntitle: \"Footer: Icons\"\nstatus: open\n---\n").ticket)
        #expect(ticket.title == "Footer: Icons")
        #expect(ticket.parseWarning == nil)
    }

    @Test func fileWithoutFrontmatterBecomesIssue() {
        let outcome = Fixtures.parse(text: "# Nur eine Notiz\n\nKein Frontmatter.")
        #expect(outcome.ticket == nil)
        #expect(outcome.issue != nil)
    }

    @Test func unknownStatusLandsInUnknownColumn() throws {
        let ticket = try #require(Fixtures.parse(text: "---\nid: X-1\ntitle: T\nstatus: wip\n---\n").ticket)
        #expect(ticket.status == "wip")
        #expect(BoardSchema.standard.column(forStatus: ticket.status) == BoardSchema.unknownColumn)
    }

    @Test func knownStatusMapsToItsColumn() {
        #expect(BoardSchema.standard.column(forStatus: "in-progress").title == "In Progress")
    }

    @Test func missingIDComesFromFileName() throws {
        let ticket = try #require(Fixtures.parse(text: "---\ntitle: T\nstatus: open\n---\n", fileName: "LIB-03-footer-mail.md").ticket)
        #expect(ticket.ticketID == "LIB-03")
    }

    @Test func unknownSeverityIsNil() throws {
        let ticket = try #require(Fixtures.parse(text: "---\nid: X-1\nseverity: urgent\n---\n").ticket)
        #expect(ticket.severity == nil)
    }

    @Test func singleBlockedByValueBecomesList() throws {
        let ticket = try #require(Fixtures.parse(text: "---\nid: X-1\nblocked_by: APP-24\n---\n").ticket)
        #expect(ticket.blockedBy == ["APP-24"])
    }

    @Test(arguments: [
        ("[]", [String]()),
        ("[APP-24]", ["APP-24"]),
        ("[A-1, 'B-2']", ["A-1", "B-2"]),
        ("C-3", ["C-3"]),
    ])
    func fallbackReadsLists(input: String, expected: [String]) {
        #expect(FallbackFrontmatterParser.list(input) == expected)
    }
}
