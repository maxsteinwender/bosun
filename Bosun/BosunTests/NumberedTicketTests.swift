import AppKit
import SwiftUI
import Testing
@testable import Bosun

/// Ticket format of some repos: `docs/tickets/` with `board.yml`, IDs without a prefix (`001`),
/// done tickets stay in the folder (no `done:` folder).
enum NumberedFixture {
    /// Like a `board.yml`: without a `done:` section.
    static let boardWithoutDone = """
    columns:
      - { status: idee, title: Idee, symbol: lightbulb, color: yellow }
      - { status: todo, title: Todo, symbol: circle, color: green }
      - { status: doing, title: Doing, symbol: hammer, color: blue }
      - { status: review, title: Review, symbol: eye, color: purple }
      - { status: done, title: Done, symbol: checkmark.circle, color: gray }
    transitions: any

    """

    /// The same columns, `done:` with a status but without a folder.
    static let boardWithDoneStatusOnly = boardWithoutDone + "done: { status: done }\n"

    static func ticket(_ id: String, status: String) -> String {
        "---\nid: \(id)\ntitle: Ticket \(id)\nstatus: \(status)\nowner: Max\nreviewer: offen\n---\n\n## Warum\nText\n"
    }
}

struct NumberedTicketIDTests {
    @Test func readsLeadingZeroIDAsText() throws {
        let url = URL(filePath: "/tmp/docs/tickets/001-a.md")
        for text in [NumberedFixture.ticket("001", status: "todo"), NumberedFixture.ticket("\"001\"", status: "todo")] {
            let fingerprint = FileFingerprint(data: Data(text.utf8), modificationDate: .now)
            let ticket = try #require(TicketParser.parse(text: text, fileURL: url, isInDoneFolder: false, fingerprint: fingerprint).ticket)
            #expect(ticket.ticketID == "001")
            #expect(ticket.parseWarning == nil)
        }
    }

    @Test func idFromFileNameWithoutPrefix() {
        #expect(TicketParser.ticketID(fromFileName: "001-avatar-rollout.md") == "001")
        #expect(TicketParser.ticketID(fromFileName: "APP-60-retrocessions.md") == "APP-60")
        #expect(TicketParser.ticketID(fromFileName: "README.md") == nil)
        #expect(TicketParser.ticketID(fromFileName: "board.yml") == nil)
    }

    @Test func nextIDWithoutPrefix() {
        #expect(NewTicketDraft.nextID(prefix: "", existing: ["001", "002"]) == "003")
        #expect(NewTicketDraft.nextID(prefix: "", existing: []) == "001")
        #expect(NewTicketDraft.nextID(prefix: "", existing: ["APP-44", "009"]) == "010")
        #expect(NewTicketDraft.nextID(prefix: "", existing: ["999"]) == "1000")
        // With a prefix, numbers without a prefix do not count.
        #expect(NewTicketDraft.nextID(prefix: "BOS", existing: ["001", "BOS-04"]) == "BOS-05")
    }

    @Test func emptyPrefixForNumericIDs() {
        #expect(TicketFilter.prefix(of: "001") == "")
        #expect(TicketFilter.prefix(of: "APP-60") == "APP")
        #expect(NewTicketDraft.isUnprefixedID("001"))
        #expect(!NewTicketDraft.isUnprefixedID(""))
        #expect(!NewTicketDraft.isUnprefixedID("X-1"))
    }

    @Test func unprefixedDraftNeedsNoPrefix() {
        var draft = NewTicketDraft(prefix: "", title: "Title", slug: "titel", unprefixed: true)
        #expect(draft.problems.isEmpty)
        #expect(draft.fileName(id: "003") == "003-titel.md")
        draft.unprefixed = false
        #expect(draft.problems == ["Prefix: 1–6 uppercase letters (A–Z)"])
    }
}

/// Git repo with `docs/tickets/` as in some repos.
final class NumberedRepo {
    let repo: GitClientTests.TemporaryRepo
    var tickets: URL { repo.root.url.appending(path: "docs/tickets") }

    init(ticketIDs: [String] = ["001", "002"], board: String = NumberedFixture.boardWithoutDone) throws {
        repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.git("rm", "-q", "-r", "backlog")
        try repo.root.write("docs/tickets/board.yml", board)
        for id in ticketIDs {
            // Numbered format: id in quotes.
            try repo.root.write("docs/tickets/\(id)-ticket-\(id).md", NumberedFixture.ticket("\"\(id)\"", status: "todo"))
        }
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "Tickets")
    }
}

struct NumberedTicketCreatorTests {
    @Test func createsNextNumberAsFileWithoutPrefix() throws {
        let numbered = try NumberedRepo()
        let schema = BoardFile.load(in: numbered.tickets, fallback: .standard).schema
        let draft = NewTicketDraft(prefix: "", title: "Avatar tauschen", slug: "avatar-swap", status: "idee", unprefixed: true)

        let outcome = try TicketCreator.create(draft, in: numbered.tickets, schema: schema)
        #expect(outcome.id == "003")
        #expect(outcome.fileURL.lastPathComponent == "003-avatar-swap.md")
        guard case .committed = outcome.git else {
            Issue.record("Expected: committed, got: \(outcome.git)")
            return
        }
        #expect(try numbered.repo.git("log", "-1", "--format=%s").trimmingCharacters(in: .whitespacesAndNewlines) == "003: new ticket (Bosun)")

        let scanned = try BacklogScanner.scan(backlogURL: numbered.tickets, schema: .standard)
        let created = try #require(scanned.tickets.first { $0.fileURL.lastPathComponent == "003-avatar-swap.md" })
        #expect(created.ticketID == "003")
        // As in some repos since 2026-11-17: `id: "003"`. Without quotes, other YAML parsers would read 010 as octal 8.
        #expect(try String(contentsOf: created.fileURL, encoding: .utf8).hasPrefix("---\nid: \"003\"\n"))
        #expect(created.status == "idee")
        #expect(scanned.issues.isEmpty)

        #expect(try TicketCreator.create(draft, in: numbered.tickets, schema: schema).id == "004")
    }
}

@MainActor
struct NumberedStoreTests {
    @Test func storeOffersUnprefixedTicketsAndCreatesThem() async throws {
        let numbered = try NumberedRepo()
        let store = BoardStore()
        await store.open(numbered.repo.root.url)   // repo folder chosen, Bosun finds docs/tickets
        #expect(store.backlogURL?.standardizedFileURL.pathComponents.suffix(2) == ["docs", "tickets"])
        #expect(store.usesUnprefixedIDs)

        var draft = store.newTicketDraft(status: nil)
        #expect(draft.unprefixed)
        #expect(draft.prefix == "")
        #expect(draft.status == "idee")   // first column, there is no "open"
        #expect(store.expectedID(for: draft.prefix) == "003")
        // IDs in quotes: shown and searched without the quotes.
        let all = store.ticketsByColumn.values.joined()
        #expect(Set(all.map(\.ticketID)) == ["001", "002"])
        var search = TicketFilter.empty
        search.text = "002"
        #expect(all.filter { search.matches($0) }.map(\.ticketID) == ["002"])
        draft.title = "Aus dem Board"
        draft.slug = "from-board"

        #expect(await store.createTicket(draft))
        #expect(store.notice?.text == "003 created · committed")
        #expect(store.requestedSelection == "003-from-board.md")
    }

    @Test func emptyTicketsFolderUsesNumbersToo() async throws {
        let numbered = try NumberedRepo(ticketIDs: [])
        let store = BoardStore()
        await store.open(numbered.tickets)
        #expect(store.usesUnprefixedIDs)
        #expect(store.expectedID(for: "") == "001")
    }

    @Test func prefixedRepoIsUnchanged() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let store = BoardStore()
        await store.open(repo.backlog)
        #expect(!store.usesUnprefixedIDs)
        let draft = store.newTicketDraft(status: nil)
        #expect(!draft.unprefixed)
        #expect(draft.prefix == "X")
    }
}

struct NumberedDoneWithoutFolderTests {
    @Test(arguments: [NumberedFixture.boardWithoutDone, NumberedFixture.boardWithDoneStatusOnly])
    func doneTicketStaysInFolder(board: String) throws {
        let folder = try TemporaryBacklog()
        try folder.write("board.yml", board)
        try folder.write("001-a.md", NumberedFixture.ticket("\"001\"", status: "review"))

        let first = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        #expect(first.issues.isEmpty)
        #expect(first.schema.doneFolder == nil)
        let schema = first.schema
        let ticket = try #require(first.tickets.first)

        let toDone = schema.destinationFolder(forStatus: "done", ticket: ticket, backlogURL: folder.url)
        #expect(toDone == nil)
        let doneURL = try TicketWriter.write(field: "status", value: "done", to: ticket, moveTo: toDone)
        #expect(doneURL == ticket.fileURL)
        #expect(!FileManager.default.fileExists(atPath: folder.url.appending(path: "done").path(percentEncoded: false)))

        let doneTicket = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)
        #expect(doneTicket.status == "done")
        #expect(!doneTicket.isInDoneFolder)
        #expect(schema.column(forStatus: "done").id == "done")

        let back = schema.destinationFolder(forStatus: "review", ticket: doneTicket, backlogURL: folder.url)
        #expect(back == nil)
        let backURL = try TicketWriter.write(field: "status", value: "review", to: doneTicket, moveTo: back)
        #expect(backURL == ticket.fileURL)
        let final = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)
        #expect(final.status == "review")
        #expect(final.ticketID == "001")
        // The status change only touches the status line, the id stays in quotes.
        let text = try String(contentsOf: backURL, encoding: .utf8)
        #expect(text == NumberedFixture.ticket("\"001\"", status: "review"))
    }
}

/// Images for review (dialog without prefix, start page with a numbered backlog), light and dark.
/// Runs only with `TEST_RUNNER_BOSUN_SNAPSHOT_DIR=<folder>`, like `SidebarRemoteTests`.
@MainActor
struct NumberedSnapshotTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] != nil))
    func snapshotsOfChangedViews() async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] ?? "/tmp")
        var numberedDraft = PreviewData.numberedStore.newTicketDraft(status: nil)
        numberedDraft.title = "Avatar auf allen Plattformen tauschen"
        numberedDraft.slug = "avatar-swap"
        var prefixedDraft = PreviewData.store.newTicketDraft(status: nil)
        prefixedDraft.title = "Kasse: FAQ-Frage zu Rückgaben"
        prefixedDraft.slug = "faq-returns"

        let views: [(String, AnyView, CGSize)] = [
            ("new-ticket-numbered", AnyView(NewTicketSheet(store: PreviewData.numberedStore, draft: numberedDraft)), CGSize(width: 600, height: 560)),
            ("new-ticket-prefixed", AnyView(NewTicketSheet(store: PreviewData.store, draft: prefixedDraft)), CGSize(width: 600, height: 560)),
            ("start-numbered", AnyView(StartView(projects: PreviewData.numberedProjectList)), CGSize(width: 900, height: 700)),
        ]
        for (name, view, size) in views {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
                                      styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: appearance)
                let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(Color.boardBackground))
                window.contentView = host
                window.orderFrontRegardless()
                try await Task.sleep(for: .milliseconds(400))
                host.layoutSubtreeIfNeeded()
                let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(appearance.rawValue).png"))
                window.close()
            }
        }
    }
}
