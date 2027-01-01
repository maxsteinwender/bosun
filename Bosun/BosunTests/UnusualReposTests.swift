import Foundation
import Testing
@testable import Bosun

/// Files and repos that are not as tidy as the ones Bosun creates itself.
@MainActor
struct UnusualReposTests {
    private func openStore(_ repo: GitClientTests.TemporaryRepo) async -> BoardStore {
        let store = BoardStore()
        store.pushQueue = PushQueue(delay: .seconds(600))
        await store.open(repo.backlog)
        return store
    }

    // MARK: Commits

    @Test func ticketThatWasNeverCommittedCanBeMovedToDoneAndBack() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write("backlog/X-3-c.md", "---\nid: X-3\nstatus: review\n---\n")
        let store = await openStore(repo)
        await store.move(try #require(store.ticket(withID: repoTicketID("X-3", in: store))), to: "done")
        #expect(store.notice?.kind == .success, "\(store.notice?.text ?? "")")
        #expect(try repo.git("status", "--porcelain").isEmpty)
        #expect(try repo.git("show", "--name-status", "--format=", "HEAD").contains("A\tbacklog/done/X-3-c.md"))

        await store.undoLastChange()
        #expect(store.notice?.kind == .success, "\(store.notice?.text ?? "")")
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    @Test func stagedButNeverCommittedTicketCanBeMoved() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write("backlog/X-3-c.md", "---\nid: X-3\nstatus: review\n---\n")
        try repo.git("add", "-A")
        let store = await openStore(repo)
        await store.move(try #require(store.ticket(withID: repoTicketID("X-3", in: store))), to: "done")
        #expect(store.notice?.kind == .success, "\(store.notice?.text ?? "")")
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    @Test func ignoredFilesDoNotStopTheOthers() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write(".gitignore", ".claude/\n")
        try repo.root.write(".claude/a.md", "a")
        try repo.root.write("backlog/b.md", "b")
        let paths = [repo.backlog.appending(path: "b.md"), repo.url.appending(path: ".claude/a.md")]
        #expect(try GitClient.commit(paths: paths, message: "Setup", in: repo.url))
        #expect(try repo.git("show", "--name-only", "--format=", "HEAD") == "backlog/b.md\n")
        #expect(try !GitClient.commit(paths: [paths[1]], message: "Setup", in: repo.url))
        #expect(TicketChange.commit(paths: [paths[1]], message: "Setup") == .notCommitted(.ignored))
    }

    @Test func failingHookIsReported() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write(".git/hooks/pre-commit", "#!/bin/sh\necho 'lint failed' >&2\nexit 1\n")
        let hook = repo.url.appending(path: ".git/hooks/pre-commit").path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        let store = await openStore(repo)
        await store.move(try #require(store.tickets(withStatus: "blocked").first), to: "open")
        #expect(store.notice?.kind == .error)
        #expect(store.notice?.text.contains("lint failed") == true)
    }

    // MARK: Calling Git

    @Test func programLeftBehindByAHookDoesNotBlock() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let time = try ContinuousClock().measure {
            try GitClient.run(["-c", "alias.leave=!sleep 30 & echo done", "leave"], in: repo.url)
        }
        #expect(time < .seconds(20))
    }

    @Test func hangingCallIsStopped() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let time = ContinuousClock().measure {
            #expect(throws: GitClient.CommandError.self) {
                try GitClient.run(["-c", "alias.hang=!exec sleep 60", "hang"], in: repo.url, timeout: 1)
            }
        }
        #expect(time < .seconds(40))
    }

    @Test func warningsAreNotPartOfTheOutput() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        #expect(try GitClient.run(["-c", "alias.warn=!echo warning >&2; echo data", "warn"], in: repo.url) == "data\n")
    }

    // MARK: Frontmatter

    @Test(arguments: [
        ("status: open  # open | done", "status: done  # open | done"),
        ("status: \"open\" # note", "status: done # note"),
        ("status: # open or done", "status: done # open or done"),
        ("status: open#1", "status: done"),
        ("status: 'a # b'", "status: done"),
    ])
    func commentBehindTheValueStays(line: String, expected: String) throws {
        #expect(try FrontmatterEditor.setField("status", to: "done", in: "---\n\(line)\r\n---\n") == "---\n\(expected)\r\n---\n")
    }

    @Test func duplicateFieldIsReadAndWrittenInTheSamePlace() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write("backlog/X-3-c.md", "---\nid: X-3\nstatus: blocked\nstatus: open\n---\n")
        let store = await openStore(repo)
        let ticket = try #require(store.ticket(withID: repoTicketID("X-3", in: store)))
        #expect(ticket.status == "open")
        await store.move(ticket, to: "in-progress")
        #expect(store.ticket(withID: repoTicketID("X-3", in: store))?.status == "in-progress")
    }

    @Test func commentIsNoReasonToRepair() throws {
        let repair = try #require(FrontmatterRepair.diagnose(frontmatter: "id: X-1\nstatus: open # note\nsource: Chat: Robin #3"))
        #expect(repair.fields.map(\.key) == ["source"])
        #expect(repair.fields.first?.value == "Chat: Robin #3")
        let fixed = try FrontmatterEditor.setField("source", to: "Chat: Robin #3", in: "---\nsource: Chat: Robin #3\n---\n")
        #expect(fixed == "---\nsource: \"Chat: Robin #3\"\n---\n")
        #expect(FallbackFrontmatterParser.parse("status: open # note\ntitle: a: b #1").status == "open")
        #expect(FallbackFrontmatterParser.parse("status: open # note\ntitle: a: b #1").title == "a: b #1")
    }

    // MARK: New tickets and undo

    @Test func numberInsideTheFileCountsForNewTickets() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.root.write("backlog/cart.md", "---\nid: X-7\nstatus: open\n---\n")
        let store = await openStore(repo)
        var draft = NewTicketDraft(prefix: "X")
        draft.title = "[Bug] Crash in [Cart]"
        draft.slug = "crash"
        #expect(await store.createTicket(draft), "\(store.notice?.text ?? "")")
        let created = try #require(store.ticketsByColumn.values.joined().first { $0.ticketID == "X-8" || $0.ticketID == "X-08" })
        #expect(created.title == "[Bug] Crash in [Cart]")
    }

    @Test func undoNeverTakesBackAnEarlierChange() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let store = await openStore(repo)
        await store.move(try #require(store.tickets(withStatus: "blocked").first), to: "open")
        #expect(store.lastChange != nil)
        await store.setSeverity(.high, for: try #require(store.tickets(withStatus: "review").first))
        #expect(store.lastChange == nil)
    }

    // MARK: History

    @Test func historyReadsWindowsLineEndingsAndSpacesInPaths() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        try repo.git("config", "diff.noprefix", "true")
        try repo.git("config", "core.autocrlf", "false")
        let folder = "backlog/X-3 my ticket.md"
        try repo.root.write(folder, "---\r\nid: X-3\r\nstatus: open # now\r\n---\r\n")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "new")
        try repo.root.write(folder, "---\r\nid: X-3\r\nstatus: review\r\n---\r\n")
        try repo.git("commit", "-q", "-a", "-m", "review")
        let result = try #require(StatusHistory.load(backlogURL: repo.backlog, schema: .standard, knownHead: nil))
        let changes = result.changes.filter { $0.ticketID == "X-3" }
        #expect(changes.map(\.to) == ["review", "open"])
        #expect(changes.first?.from == "open")
    }

    @Test func doneDatesFollowNewCommitsAndRewrittenHistory() throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let done = repo.backlog.appending(path: "done")
        try repo.root.write("backlog/done/X-3.md", "a")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "three")
        #expect(DoneDates.fromGit(doneFolder: done).keys.sorted() == ["X-3.md"])
        try repo.root.write("backlog/done/X-4.md", "completely different text")
        try repo.git("add", "-A")
        try repo.git("commit", "-q", "-m", "four")
        #expect(DoneDates.fromGit(doneFolder: done).keys.sorted() == ["X-3.md", "X-4.md"])
        try repo.git("commit", "-q", "--amend", "-m", "four again")
        #expect(DoneDates.fromGit(doneFolder: done).keys.sorted() == ["X-3.md", "X-4.md"])
    }

    // MARK: Projects

    @Test func projectAddedByHandSurvivesItsProjectsFolder() throws {
        let defaults = try #require(UserDefaults(suiteName: "bosun-test-\(UUID().uuidString)"))
        let project = Project(path: "/tmp/none/app/backlog", lastOpened: .now)
        defaults.set(try JSONEncoder().encode([project]), forKey: "projects")
        let list = ProjectList(defaults: defaults)
        list.apply(found: [.init(backlogPath: project.path, root: "/tmp/none"), .init(backlogPath: "/tmp/none/b/backlog", root: "/tmp/none")])
        #expect(list.projects.count == 2)
        list.apply(found: [])
        #expect(list.projects.map(\.path) == [project.path])
        #expect(list.projects.first?.origin == nil)
    }

    private func repoTicketID(_ id: String, in store: BoardStore) -> Ticket.ID {
        store.ticketsByColumn.values.joined().first { $0.ticketID == id }!.id
    }
}
