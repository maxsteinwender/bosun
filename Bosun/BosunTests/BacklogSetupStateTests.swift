import Foundation
import Testing
@testable import Bosun

/// Project without a backlog: set it up first, then show the board.
struct BacklogSetupStateTests {
    static let board = "columns:\n  - { status: open, title: Offen }\n  - { status: done, title: Erledigt }\n"

    private func load(_ url: URL) throws -> ScanResult {
        try BacklogScanner.load(backlogURL: url, schema: .standard)
    }

    @Test func repoWithoutBacklogNeedsSetupWithoutReadingItsFiles() throws {
        let repo = try TemporaryBacklog()
        try repo.write("README.md", "# Projekt\n")
        try repo.write("CLAUDE.md", "Regeln\n")

        let result = try load(repo.url)

        #expect(result.needsSetup)
        #expect(result.issues.isEmpty)   // before: two "not readable"
        #expect(result.tickets.isEmpty)
        #expect(result.relocatedBacklog == nil)
    }

    @Test func emptyBacklogFolderNeedsSetup() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/README.md", "# Alt\n")   // README does not count as a ticket

        #expect(try load(repo.url.appending(path: "backlog")).needsSetup)
    }

    @Test func boardFileAloneIsAnEmptyBoard() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/board.yml", Self.board)

        let result = try load(repo.url.appending(path: "backlog"))
        #expect(!result.needsSetup)
        #expect(result.tickets.isEmpty)
        #expect(result.schema.columns.map(\.id) == ["open", "done"])
    }

    @Test func ticketsWithoutBoardFileAreSetUp() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", "---\nid: X-1\nstatus: open\n---\n")

        #expect(try !load(repo.url.appending(path: "backlog")).needsSetup)
    }

    /// A ticket folder you picked yourself with a different name stays a board, even when everything is done.
    @Test func folderWithOnlyDoneTicketsIsSetUp() throws {
        let folder = try TemporaryBacklog()
        try folder.write("done/X-1-a.md", "---\nid: X-1\nstatus: done\n---\n")

        #expect(!BacklogScanner.isFolderWithoutBacklog(folder.url))
        #expect(try !load(folder.url).needsSetup)
    }

    @Test func brokenFileInBacklogKeepsTheWarning() throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", "Kein Frontmatter\n")

        let result = try load(repo.url.appending(path: "backlog"))
        #expect(!result.needsSetup)
        #expect(result.issues.count == 1)
    }

    @Test func reportsBacklogThatAppearedLater() throws {
        let repo = try TemporaryBacklog()
        try repo.write("README.md", "# Projekt\n")
        #expect(try load(repo.url).relocatedBacklog == nil)

        try repo.write("backlog/board.yml", Self.board)
        let result = try load(repo.url)
        #expect(result.needsSetup)
        #expect(result.relocatedBacklog?.lastPathComponent == "backlog")
    }

    @MainActor
    @Test func storeSwitchesToBoardOnceBoardFileExists() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/README.md", "# Alt\n")
        let store = BoardStore()
        store.syncsOnOpen = false
        await store.open(repo.url.appending(path: "backlog"))
        #expect(store.needsSetup)
        #expect(store.setupFolder?.standardizedFileURL == repo.url.standardizedFileURL)

        try repo.write("backlog/board.yml", Self.board)
        await store.reload()

        #expect(!store.needsSetup)
        #expect(store.issues.isEmpty)
    }
}

@MainActor
struct ProjectWithoutBacklogTests {
    private func freshDefaults() -> UserDefaults {
        let name = "bosun.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func addingRepoWithoutBacklogShowsSetupNotWarnings() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("README.md", "# Projekt\n")
        let list = ProjectList(defaults: freshDefaults())

        await list.add(repo.url)

        #expect(list.projects.count == 1)
        let store = try #require(list.selectedStore)
        #expect(store.needsSetup)
        #expect(store.issues.isEmpty)
        #expect(store.setupFolder?.standardizedFileURL == repo.url.standardizedFileURL)
    }

    @Test func installingReplacesTheEntryInsteadOfAddingASecond() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("README.md", "# Projekt\n")
        let list = ProjectList(defaults: freshDefaults())
        await list.add(repo.url)
        let oldPath = try #require(list.selectedPath)

        let error = await list.installBacklog(BacklogSetup(prefix: "WEB", projectName: "Website"), in: repo.url, replacing: oldPath)

        #expect(error == nil)
        #expect(list.projects.count == 1)
        #expect(list.selectedPath == list.projects.first?.path)
        #expect(list.selected?.url.lastPathComponent == "backlog")
        let store = try #require(list.selectedStore)
        #expect(!store.needsSetup)
        #expect(store.issues.isEmpty)
    }

    @Test func relocateKeepsOriginAndPlace() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/board.yml", BacklogSetupStateTests.board)
        let oldPath = Project.normalize(repo.url.path(percentEncoded: false))
        let projects = [
            Project(path: "/tmp/a-erstes/backlog", lastOpened: .now),
            Project(path: oldPath, lastOpened: .distantPast.addingTimeInterval(1), origin: "/Users/robin/Projekte"),
            Project(path: "/tmp/z-letztes/backlog", lastOpened: .now),
        ]
        let list = ProjectList(projects: projects, stores: [:], selectedPath: oldPath)

        await list.relocate(from: oldPath, to: repo.url.appending(path: "backlog"))

        #expect(list.projects.count == 3)
        let moved = list.projects[1]
        #expect(moved.url.lastPathComponent == "backlog")
        #expect(moved.origin == "/Users/robin/Projekte")
        #expect(moved.lastOpened == projects[1].lastOpened)
        #expect(list.selectedPath == moved.path)
        #expect(list.store(for: moved)?.needsSetup == false)
    }

    @Test(.timeLimit(.minutes(1)))
    func backlogCreatedOutsideBosunReplacesTheEntry() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("README.md", "# Projekt\n")
        let list = ProjectList(defaults: freshDefaults())
        await list.add(repo.url)

        // As with the install prompt: Claude creates the backlog, Bosun reloads.
        try repo.write("backlog/board.yml", BacklogSetupStateTests.board)
        await list.selectedStore?.reload()
        for _ in 0..<100 where list.selected?.url.lastPathComponent != "backlog" {
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(list.projects.count == 1)
        #expect(list.selected?.url.lastPathComponent == "backlog")
    }
}
