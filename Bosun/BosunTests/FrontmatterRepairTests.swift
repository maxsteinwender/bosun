import Foundation
import Testing
@testable import Bosun

/// YAML warning with cause and repair.
@MainActor
struct FrontmatterRepairTests {
    /// A source with a colon in the middle of the value, as found in real tickets.
    private let mkt03Source = "Board „Website“, Karte „Newsfeed: Filter nach Thema“ (Medium, https://example.com/karte/17); Robin, 20.10.2026"

    private var mkt03Frontmatter: String {
        """
        id: MKT-03
        title: Newsfeed – Filter nach Thema
        status: open
        mode: plan-first
        severity: mittel
        target: acme.org
        source: \(mkt03Source)
        blocked_by: []
        """
    }

    @Test func findsTheBrokenLineOfMKT03() throws {
        let repair = try #require(FrontmatterRepair.diagnose(frontmatter: mkt03Frontmatter))
        #expect(repair.fields.map(\.key) == ["source"])
        #expect(repair.fields.first?.value == mkt03Source)
        #expect(repair.fields.first?.reason == "colon followed by a space in the value")
    }

    @Test func ignoresValidAndStructuredValues() {
        #expect(FrontmatterRepair.problem(in: "[]") == nil)
        #expect(FrontmatterRepair.problem(in: "\"schon: gequotet\"") == nil)
        #expect(FrontmatterRepair.problem(in: "Max, 20.10.2026, Chat") == nil)
        #expect(FrontmatterRepair.problem(in: "Farbe #3 im Text") == nil)
        #expect(FrontmatterRepair.problem(in: "Endet mit:") == "colon at the end of the value")
    }

    @Test func twoBrokenFields() throws {
        let repair = try #require(FrontmatterRepair.diagnose(frontmatter: "id: X-1\ntitle: Titel: mit Doppelpunkt\nstatus: open\nsource: Chat: Max"))
        #expect(repair.fields.map(\.key) == ["title", "source"])
    }

    @Test func otherYamlErrorsAreNotOffered() {
        // Wrong indentation: quotes do not help, so no offer.
        #expect(FrontmatterRepair.diagnose(frontmatter: "id: X-1\n  status: open\ntitle: a: b") == nil)
    }

    @Test func parserAttachesRepair() {
        let text = "---\n\(mkt03Frontmatter)\n---\n\n## Problem\nText\n"
        let url = URL(filePath: "/tmp/MKT-03-news-topic-filter.md")
        guard case .ticket(let ticket) = TicketParser.parse(text: text, fileURL: url, isInDoneFolder: false,
                                                             fingerprint: FileFingerprint(data: Data(text.utf8), modificationDate: .now)) else {
            Issue.record("not a ticket"); return
        }
        #expect(ticket.parseWarning != nil)
        #expect(ticket.repair?.fields.map(\.key) == ["source"])
        #expect(ticket.source == mkt03Source)
    }

    @Test func repairWritesOneLineCommitsAndClearsTheWarning() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let original = "---\n\(mkt03Frontmatter)\n---\n\n## Problem\n`/news` listet alles. Der\nPrototyp hat Filter:  ja\n"
        try repo.root.write("backlog/MKT-03-news-topic-filter.md", original)
        try repo.git("add", "backlog/MKT-03-news-topic-filter.md")
        try repo.git("commit", "-q", "-m", "MKT-03 kaputt")

        let store = BoardStore(schema: .standard)
        await store.open(repo.backlog)
        let broken = try #require(store.tickets(withStatus: "open").first { $0.ticketID == "MKT-03" })
        #expect(broken.repair != nil)

        await store.repairFrontmatter(broken)

        let written = try String(contentsOf: repo.backlog.appending(path: "MKT-03-news-topic-filter.md"), encoding: .utf8)
        let before = original.components(separatedBy: "\n")
        let after = written.components(separatedBy: "\n")
        #expect(before.count == after.count)
        let changed = zip(before, after).filter { $0 != $1 }
        #expect(changed.count == 1)
        #expect(changed.first?.1 == "source: \"\(mkt03Source)\"")

        let fixed = try #require(store.tickets(withStatus: "open").first { $0.ticketID == "MKT-03" })
        #expect(fixed.parseWarning == nil)
        #expect(fixed.repair == nil)
        #expect(fixed.source == mkt03Source)
        #expect(try repo.git("log", "-1", "--format=%s").contains("MKT-03: put source in quotes (Bosun)"))
        #expect(try repo.git("status", "--porcelain").isEmpty)
        #expect(store.lastChange == nil)
    }
}
