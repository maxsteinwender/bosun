import Foundation
import Testing
@testable import Bosun

struct BacklogScannerTests {
    @Test func readsFixtureBacklogAndDoneFolder() throws {
        let result = try BacklogScanner.scan(backlogURL: Fixtures.backlogURL, schema: .standard)

        #expect(result.issues.isEmpty)
        #expect(Set(result.tickets.map(\.ticketID)) == ["APP-44", "APP-49", "APP-52", "APP-53"])
        #expect(result.tickets.filter(\.isInDoneFolder).count == 3)
    }

    @Test func skipsReadmeSubfoldersAndOtherFiles() throws {
        let folder = try TemporaryBacklog()
        try folder.write("README.md", "---\nid: X-0\nstatus: open\n---\n")
        try folder.write("notes.txt", "not a ticket")
        try folder.write("sources/2026-10-01-mail-kunde.md", "---\nid: X-9\n---\n")
        try folder.write("X-1-real.md", "---\nid: X-1\ntitle: Echt\nstatus: open\n---\n")

        let result = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        #expect(result.tickets.map(\.ticketID) == ["X-1"])
        #expect(result.issues.isEmpty)
    }

    @Test func reportsFileWithoutFrontmatter() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-2-broken.md", "# Nur Text")

        let result = try BacklogScanner.scan(backlogURL: folder.url, schema: .standard)
        #expect(result.tickets.isEmpty)
        #expect(result.issues.map(\.fileURL.lastPathComponent) == ["X-2-broken.md"])
    }

    @Test func worksWithoutDoneFolder() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\n---\n")
        #expect(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.count == 1)
    }

    @Test func fingerprintChangesWithContent() throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: open\n---\n")
        let before = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\n")
        let after = try #require(try BacklogScanner.scan(backlogURL: folder.url, schema: .standard).tickets.first)

        #expect(before.fingerprint.sha256 != after.fingerprint.sha256)
    }

    @Test func resolvesRepoFolderToBacklogSubfolder() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", "---\nid: X-1\n---\n")

        #expect(BacklogScanner.resolveBacklogFolder(repo.url).lastPathComponent == "backlog")
        let backlog = repo.url.appending(path: "backlog")
        #expect(BacklogScanner.resolveBacklogFolder(backlog) == backlog)
    }

    @Test func resolvesRepoFolderToDocsBacklog() throws {
        let repo = try TemporaryBacklog()
        try repo.write("CLAUDE.md", "# Repo\n")
        try repo.write("docs/backlog/PB-1-a.md", "---\nid: PB-1\n---\n")

        let resolved = BacklogScanner.resolveBacklogFolder(repo.url)
        #expect(resolved.pathComponents.suffix(2) == ["docs", "backlog"])
    }

    @Test func docsBacklogWithOnlyBoardYmlCounts() throws {
        let repo = try TemporaryBacklog()
        try repo.write("docs/backlog/board.yml", "columns: []\n")

        #expect(BacklogScanner.resolveBacklogFolder(repo.url).pathComponents.suffix(2) == ["docs", "backlog"])
    }

    @Test func rootBacklogWinsOverDocsBacklog() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", "---\nid: X-1\n---\n")
        try repo.write("docs/backlog/PB-1-a.md", "---\nid: PB-1\n---\n")

        #expect(BacklogScanner.resolveBacklogFolder(repo.url).pathComponents.suffix(2) != ["docs", "backlog"])
        #expect(BacklogScanner.resolveBacklogFolder(repo.url).lastPathComponent == "backlog")
    }

    @Test func docsBacklogWithoutTicketsIsIgnored() throws {
        let repo = try TemporaryBacklog()
        try repo.write("docs/backlog/notes.md", "# Nur Notizen\n")

        #expect(BacklogScanner.resolveBacklogFolder(repo.url) == repo.url)
    }

    // MARK: docs/tickets (numbered backlog)

    @Test func resolvesRepoFolderToDocsTicketsWithBoardFile() throws {
        let repo = try TemporaryBacklog()
        try repo.write("docs/tickets/board.yml", "columns: []\n")
        try repo.write("docs/tickets/001-a.md", "---\nid: 001\n---\n")

        let resolved = BacklogScanner.resolveBacklogFolder(repo.url)
        #expect(resolved.pathComponents.suffix(2) == ["docs", "tickets"])
        #expect(BacklogScanner.resolveBacklogFolder(resolved) == resolved)
    }

    @Test func docsTicketsWithoutBoardFileIsIgnored() throws {
        let repo = try TemporaryBacklog()
        try repo.write("docs/tickets/001-a.md", "---\nid: 001\n---\n")

        #expect(BacklogScanner.resolveBacklogFolder(repo.url) == repo.url)
    }

    @Test func backlogFoldersWinOverDocsTickets() throws {
        let repo = try TemporaryBacklog()
        try repo.write("docs/tickets/board.yml", "columns: []\n")
        try repo.write("docs/backlog/PB-1-a.md", "---\nid: PB-1\n---\n")
        #expect(BacklogScanner.resolveBacklogFolder(repo.url).pathComponents.suffix(2) == ["docs", "backlog"])

        try repo.write("backlog/X-1-a.md", "---\nid: X-1\n---\n")
        #expect(BacklogScanner.resolveBacklogFolder(repo.url).lastPathComponent == "backlog")
    }

    @Test func missingFolderThrows() {
        let missing = URL(filePath: "/tmp/bosun-does-not-exist-\(UUID().uuidString)")
        #expect(throws: (any Error).self) {
            try BacklogScanner.scan(backlogURL: missing, schema: .standard)
        }
    }
}

/// A throwaway folder in the temporary directory that disappears again when the test cleans up.
final class TemporaryBacklog {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "bosun-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func write(_ relativePath: String, _ text: String) throws {
        let fileURL = url.appending(path: relativePath)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
