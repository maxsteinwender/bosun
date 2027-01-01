import Foundation
import Testing
@testable import Bosun

/// Sync with the remote on temp repos: a second clone pushes tickets like an automation on another machine.
/// Serialized, like the push tests: many Git processes at once make timings unpredictable under load.
@MainActor
@Suite(.serialized)
struct RemoteSyncTests {
    /// A second clone of the same remote, "the other machine".
    final class OtherClone {
        let folder: TemporaryBacklog
        var url: URL { folder.url.appending(path: "clone") }

        init(of repo: GitClientTests.TemporaryRepo) throws {
            folder = try TemporaryBacklog()
            try GitClient.run(["clone", "-q", repo.remote.url.path(percentEncoded: false), "clone"], in: folder.url)
            try git("config", "user.name", "Automat")
            try git("config", "user.email", "mini@example.invalid")
            try git("config", "commit.gpgsign", "false")
        }

        @discardableResult
        func git(_ arguments: String...) throws -> String {
            try GitClient.run(arguments, in: url)
        }

        /// Creates files, commits and pushes.
        func push(_ files: [String: String], message: String = "MKT: neues Ticket (Automat)") throws {
            for (path, text) in files {
                let fileURL = url.appending(path: path)
                try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: fileURL, atomically: true, encoding: .utf8)
            }
            try git("add", "-A")
            try git("commit", "-q", "-m", message)
            try git("push", "-q")
        }
    }

    private let newTicket = ["backlog/X-3-c.md": "---\nid: X-3\ntitle: Aus dem Chat\nstatus: open\n---\nText\n"]

    private func openStore(_ repo: GitClientTests.TemporaryRepo, autoPull: Bool = true, queue: PushQueue = PushQueue(delay: .milliseconds(100))) async -> BoardStore {
        let store = BoardStore(schema: .standard)
        store.syncsOnOpen = false
        store.autoPullOverride = autoPull
        store.pushQueue = queue
        await store.open(repo.backlog)
        return store
    }

    private func head(_ repo: GitClientTests.TemporaryRepo) throws -> String {
        try repo.git("rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func waitUntil(timeout: Duration = .seconds(60), _ condition: () throws -> Bool) async rethrows {
        let deadline = ContinuousClock.now + timeout
        while try !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func fetchSeesIncomingTicketWithoutTouchingTheWorkTree() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo, autoPull: false)
        #expect(store.remoteHost?.provider == .local)
        try OtherClone(of: repo).push(newTicket)
        let before = try head(repo)

        await store.syncWithRemote(.background)

        guard case .incoming(let status) = store.remoteState else {
            Issue.record("Expected: incoming, got: \(store.remoteState)")
            return
        }
        #expect(status.behind == 1)
        #expect(status.incomingTickets == [.init(fileName: "X-3-c.md", ticketID: "X-3", title: "Aus dem Chat", change: .added)])
        #expect(status.incomingOnlyBacklog)
        #expect(try head(repo) == before)
        #expect(!FileManager.default.fileExists(atPath: repo.backlog.appending(path: "X-3-c.md").path(percentEncoded: false)))
        #expect(store.lastRemoteCheck != nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func onlyTicketsArePulledAndMarkedNew() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        try OtherClone(of: repo).push(newTicket)
        var external: [StatusChange] = []
        store.onExternalChanges = { external += $0 }

        await store.syncWithRemote(.background)

        #expect(store.remoteState == .upToDate)
        #expect(try repo.git("rev-parse", "HEAD") == repo.git("rev-parse", "@{u}"))
        #expect(store.tickets(withStatus: "open").map(\.ticketID) == ["X-3"])
        #expect(store.newFromRemote == ["X-3-c.md"])
        #expect(store.notice?.text == "1 ticket pulled from the remote: X-3")
        // No second banner "new in Open": the feedback message already says so.
        #expect(external.isEmpty)

        let ticket = try #require(store.tickets(withStatus: "open").first)
        store.markSeen(ticket.fileURL.lastPathComponent)
        #expect(store.newFromRemote.isEmpty)
        #expect(NewTicketMarks.load(for: repo.backlog.path(percentEncoded: false)).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func codeWaitsForTheButton() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        var files = newTicket
        files["src/app.swift"] = "print(1)\n"
        try OtherClone(of: repo).push(files)
        let before = try head(repo)

        await store.syncWithRemote(.background)
        guard case .incoming(let status) = store.remoteState else {
            Issue.record("Expected: incoming, got: \(store.remoteState)")
            return
        }
        #expect(!status.incomingOnlyBacklog)
        #expect(try head(repo) == before)

        await store.updateFromRemote()
        #expect(store.remoteState == .upToDate)
        #expect(FileManager.default.fileExists(atPath: repo.url.appending(path: "src/app.swift").path(percentEncoded: false)))
        #expect(store.tickets(withStatus: "open").map(\.ticketID) == ["X-3"])
    }

    @Test(.timeLimit(.minutes(1)))
    func uncommittedChangeInTheWayBlocksAndStaysUntouched() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        try OtherClone(of: repo).push(["backlog/X-1-a.md": "---\nid: X-1\nstatus: done\n---\nBody\n"], message: "X-1: status review → done (Claude)")
        let local = "---\nid: X-1\nstatus: review\n---\nBody, lokal ergänzt\n"
        try repo.root.write("backlog/X-1-a.md", local)

        await store.syncWithRemote(.manual)

        #expect(store.remoteState == .blocked(paths: ["backlog/X-1-a.md"], status: store.remoteState.waiting ?? RemoteStatus()))
        #expect(try String(contentsOf: repo.backlog.appending(path: "X-1-a.md"), encoding: .utf8) == local)
    }

    @Test(.timeLimit(.minutes(1)))
    func rejectedPushRebasesOwnCommitsAndPushes() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let queue = PushQueue(delay: .milliseconds(100), retryDelays: [.seconds(60)])
        let store = await openStore(repo, queue: queue)
        queue.onRejected = { _ in Task { await store.syncWithRemote(.pushRejected) } }
        try OtherClone(of: repo).push(newTicket)

        let ticket = try #require(store.tickets(withStatus: "blocked").first)
        await store.move(ticket, to: "open")

        // Rejected first, then pulled, own commit on top, then pushed.
        await waitUntil { (try? repo.git("rev-parse", "HEAD") == repo.git("rev-parse", "@{u}")) == true && queue.state(for: store.repoRoot) == .idle }
        let remoteLog = try GitClient.run(["log", "--format=%s", "-3"], in: repo.remote.url)
        #expect(remoteLog.hasPrefix("X-2: status blocked → open (Bosun)"))
        #expect(remoteLog.contains("MKT: neues Ticket (Automat)"))
        #expect(try repo.git("log", "--merges", "--format=%h").isEmpty, "no merge commit")
        #expect(store.tickets(withStatus: "open").map(\.ticketID).sorted() == ["X-2", "X-3"])
    }

    @Test(.timeLimit(.minutes(1)))
    func foreignLocalCommitsNeedManualMerge() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        try OtherClone(of: repo).push(newTicket)
        try repo.root.write("src/index.astro", "<h1>Neu</h1>\n")
        try repo.git("add", "src/index.astro")
        try repo.git("commit", "-q", "-m", "Neue Startseite")
        let before = try head(repo)

        await store.syncWithRemote(.manual)

        #expect(store.remoteState == .diverged(.foreignLocalCommits, status: store.remoteState.waiting ?? RemoteStatus()))
        #expect(try head(repo) == before)
    }

    @Test(.timeLimit(.minutes(1)))
    func unreachableRemoteIsReportedQuietly() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        let away = repo.remote.url.deletingLastPathComponent().appending(path: "remote-weg-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: repo.remote.url, to: away)
        defer { try? FileManager.default.moveItem(at: away, to: repo.remote.url) }

        await store.syncWithRemote(.manual)

        guard case .unreachable(_, let needsSignIn) = store.remoteState else {
            Issue.record("Expected: unreachable, got: \(store.remoteState)")
            return
        }
        #expect(!needsSignIn)
        #expect(store.notice == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func newTicketSkipsIDsAlreadyOnTheRemote() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        let store = await openStore(repo)
        var files = newTicket
        files["src/app.swift"] = "print(1)\n"
        try OtherClone(of: repo).push(files)

        let draft = NewTicketDraft(prefix: "X", title: "Lokal angelegt", slug: "local", status: "open", severity: .idea, mode: "direct")
        #expect(await store.createTicket(draft))

        // X-3 is already on the remote (with code, so not pulled): the new ticket becomes X-04, not X-03.
        let names = try FileManager.default.contentsOfDirectory(atPath: repo.backlog.path(percentEncoded: false))
        #expect(names.contains("X-04-local.md"), "\(names)")
        #expect(!names.contains("X-03-local.md"))
    }

    @Test func remoteHostIsReadFromTheRepo() async throws {
        let repo = try GitClientTests.TemporaryRepo()
        try repo.git("remote", "set-url", "origin", "git@github.com:acme/acme-website.git")
        let host = await BoardStore.remoteHostInBackground(repo.url)
        #expect(host?.provider == .github)
        #expect(host?.path == "acme/acme-website")
        let withoutRemote = try GitClientTests.TemporaryRepo(withRemote: false)
        #expect(await BoardStore.remoteHostInBackground(withoutRemote.url) == nil)
    }
}
