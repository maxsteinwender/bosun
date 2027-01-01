import Foundation
import Testing
@testable import Bosun

/// Tests commit and push against a throwaway repo with a local bare remote. Never against real repos.
struct GitClientTests {
    /// Repo with `backlog/`, a first commit and optionally a remote.
    final class TemporaryRepo {
        let root: TemporaryBacklog
        let remote: TemporaryBacklog
        var url: URL { root.url }
        var backlog: URL { root.url.appending(path: "backlog") }

        init(withRemote: Bool = true) throws {
            root = try TemporaryBacklog()
            remote = try TemporaryBacklog()
            try git("init", "-q", "-b", "main")
            try git("config", "user.name", "Bosun Test")
            try git("config", "user.email", "bosun-test@example.invalid")
            try git("config", "commit.gpgsign", "false")
            try root.write("backlog/X-1-a.md", "---\nid: X-1\nstatus: review\n---\nBody\n")
            try root.write("backlog/X-2-b.md", "---\nid: X-2\nstatus: blocked\n---\n")
            try git("add", "-A")
            try git("commit", "-q", "-m", "Initial")
            if withRemote {
                try GitClient.run(["init", "-q", "--bare", "-b", "main"], in: remote.url)
                try git("remote", "add", "origin", remote.url.path(percentEncoded: false))
                try git("push", "-q", "-u", "origin", "main")
            }
        }

        @discardableResult
        func git(_ arguments: String...) throws -> String {
            try GitClient.run(arguments, in: root.url)
        }

        func ticket(_ name: String) throws -> Ticket {
            let tickets = try BacklogScanner.scan(backlogURL: backlog, schema: .standard).tickets
            return try #require(tickets.first { $0.fileURL.lastPathComponent == name })
        }
    }

    @Test func findsRepoRoot() throws {
        let repo = try TemporaryRepo(withRemote: false)
        let root = try #require(GitClient.repoRoot(for: repo.backlog))
        #expect(root.resolvingSymlinksInPath().standardizedFileURL == repo.url.resolvingSymlinksInPath().standardizedFileURL)
        #expect(GitClient.repoRoot(for: FileManager.default.temporaryDirectory) == nil)
    }

    @Test func statusChangeIsCommittedThenPushedByQueue() async throws {
        let repo = try TemporaryRepo()
        let ticket = try repo.ticket("X-2-b.md")

        let outcome = try await TicketChange.apply(
            field: "status", value: "open", to: ticket, moveTo: nil,
            commitMessage: "X-2: status blocked → open (Bosun)"
        )

        guard case .committed(let root) = outcome.git else {
            Issue.record("Expected: committed, got: \(outcome.git)")
            return
        }
        #expect(try repo.git("log", "-1", "--format=%s").trimmingCharacters(in: .whitespacesAndNewlines) == "X-2: status blocked → open (Bosun)")
        #expect(try repo.git("show", "--name-only", "--format=", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines) == "backlog/X-2-b.md")
        #expect(try repo.git("status", "--porcelain").isEmpty)
        // Not pushed yet: the queue does that in the background.
        #expect(!(try GitClient.run(["log", "-1", "--format=%s"], in: repo.remote.url)).contains("X-2: status blocked → open"))
        guard case .success = await PushQueue.pushInBackground(root) else {
            Issue.record("Push failed")
            return
        }
        let remoteHead = try GitClient.run(["log", "-1", "--format=%s"], in: repo.remote.url)
        #expect(remoteHead.contains("X-2: status blocked → open"))
    }

    @Test func moveToDoneIsOneCommitWithRename() async throws {
        let repo = try TemporaryRepo()
        let ticket = try repo.ticket("X-1-a.md")
        let destination = BoardSchema.standard.destinationFolder(forStatus: "done", ticket: ticket, backlogURL: repo.backlog)

        let outcome = try await TicketChange.apply(
            field: "status", value: "done", to: ticket, moveTo: destination,
            commitMessage: "X-1: status review → done (Bosun)"
        )

        guard case .committed = outcome.git else {
            Issue.record("Expected: committed, got: \(outcome.git)")
            return
        }
        let changes = try repo.git("show", "--name-status", "--format=", "-M", "HEAD")
        #expect(changes.contains("backlog/X-1-a.md"))
        #expect(changes.contains("backlog/done/X-1-a.md"))
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    @Test func otherStagedFilesStayOutOfTheCommit() async throws {
        let repo = try TemporaryRepo()
        try repo.root.write("notes.md", "fremd")
        try repo.git("add", "notes.md")
        let ticket = try repo.ticket("X-2-b.md")

        _ = try await TicketChange.apply(field: "severity", value: "hoch", to: ticket, moveTo: nil, commitMessage: "X-2: severity → hoch (Bosun)")

        #expect(try repo.git("show", "--name-only", "--format=", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines) == "backlog/X-2-b.md")
        #expect(try repo.git("status", "--porcelain").contains("A  notes.md"))
    }

    @Test func repoWithoutRemoteCommitsLocallyWithoutError() async throws {
        let repo = try TemporaryRepo(withRemote: false)
        let ticket = try repo.ticket("X-2-b.md")

        let outcome = try await TicketChange.apply(field: "status", value: "open", to: ticket, moveTo: nil, commitMessage: "X-2: status blocked → open (Bosun)")

        guard case .committed(let root) = outcome.git else {
            Issue.record("Expected: committed, got: \(outcome.git)")
            return
        }
        // Without an upstream there is nothing to push, which is not an error.
        guard case .success = await PushQueue.pushInBackground(root) else {
            Issue.record("Push must not fail without a remote")
            return
        }
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-2: status blocked → open"))
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    @Test func realPushFailureKeepsLocalCommit() async throws {
        let repo = try TemporaryRepo()
        // The remote disappears but the upstream stays configured: a real push error.
        try FileManager.default.removeItem(at: repo.remote.url)
        let ticket = try repo.ticket("X-2-b.md")

        let outcome = try await TicketChange.apply(field: "status", value: "open", to: ticket, moveTo: nil, commitMessage: "X-2: status blocked → open (Bosun)")

        guard case .committed(let root) = outcome.git, case .failure = await PushQueue.pushInBackground(root) else {
            Issue.record("Expected: committed and push failed, got: \(outcome.git)")
            return
        }
        #expect(try repo.git("log", "-1", "--format=%s").contains("X-2: status blocked → open"))
        #expect(try repo.git("status", "--porcelain").isEmpty)
    }

    @Test func folderWithoutGitIsFine() async throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: blocked\n---\n")
        let ticket = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)

        let outcome = try await TicketChange.apply(field: "status", value: "open", to: ticket, moveTo: nil, commitMessage: "egal")
        #expect(outcome.git == .notCommitted(.noRepository))
    }
}
