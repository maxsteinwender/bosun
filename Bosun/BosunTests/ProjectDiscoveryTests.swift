import Foundation
import Testing
@testable import Bosun

struct ProjectDiscoveryTests {
    private let ticket = "---\nid: X-1\nstatus: open\n---\nText\n"

    /// Builds a project folder with typical cases.
    private func makeRoot() throws -> TemporaryBacklog {
        let root = try TemporaryBacklog()
        try root.write("repo-a/backlog/X-1-a.md", ticket)                    // depth 2
        try root.write("repo-b/docs/backlog/PB-1-b.md", ticket)              // depth 3
        try root.write("repo-c/backlog/README.md", "# nur Readme")           // no tickets
        try root.write("repo-d/backlog/notes.md", "kein Frontmatter")        // no tickets
        try root.write("repo-e/node_modules/x/backlog/X-1-a.md", ticket)     // skipped
        try root.write("_Archiv/alt/backlog/X-1-a.md", ticket)               // skipped
        try root.write("repo-f/a/b/backlog/X-1-a.md", ticket)                // too deep
        try root.write(".versteckt/backlog/X-1-a.md", ticket)                // hidden
        try root.write("repo-g/docs/tickets/board.yml", "columns: []\n")    // Numbered format
        try root.write("repo-g/docs/tickets/001-a.md", "---\nid: 001\n---\n")
        try root.write("repo-h/docs/tickets/001-a.md", "---\nid: 001\n---\n") // without board.yml
        try root.write("repo-i/tickets/board.yml", "columns: []\n")          // not under docs/
        return root
    }

    @Test func findsBacklogsUpToDepthThreeAndSkipsTheRest() throws {
        let root = try makeRoot()
        let rootPath = Project.normalize(root.url.path(percentEncoded: false))
        let found = ProjectDiscovery.find(in: [rootPath])
        let names = found.map { Project(path: $0.backlogPath, lastOpened: .now, origin: $0.root).name }
        #expect(names == ["repo-a", "repo-b", "repo-g"])
        #expect(found.allSatisfy { $0.root == rootPath })
    }

    @Test func nameRule() {
        #expect(Project(path: "/r/repo/docs/backlog", lastOpened: .now, origin: "/r").name == "repo")
        #expect(Project(path: "/x/repo/docs/backlog", lastOpened: .now).name == "repo")
        #expect(Project(path: "/x/repo/backlog", lastOpened: .now).name == "repo")
        #expect(Project(path: "/x/plain", lastOpened: .now).name == "plain")
        #expect(Project(path: "/x/deck/docs/tickets", lastOpened: .now).name == "deck")
        #expect(Project(path: "/r/deck/docs/tickets", lastOpened: .now, origin: "/r").name == "deck")
        #expect(Project(path: "/x/repo/tickets", lastOpened: .now).name == "tickets")
        #expect(Project.normalize("/x/repo/backlog/") == "/x/repo/backlog")
    }
}

@MainActor
struct ProjectRootsTests {
    private func freshDefaults() -> UserDefaults {
        let name = "bosun.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func rootsAddProjectsHidingSticksAndRemovingRootRemovesThem() async throws {
        let defaults = freshDefaults()
        let root = try TemporaryBacklog()
        try root.write("repo-a/backlog/X-1-a.md", "---\nid: X-1\nstatus: review\n---\n")
        try root.write("repo-b/backlog/Y-1-b.md", "---\nid: Y-1\nstatus: open\n---\n")
        let manual = try TemporaryBacklog()
        try manual.write("Z-1-c.md", "---\nid: Z-1\nstatus: open\n---\n")

        let list = ProjectList(defaults: defaults)
        await list.add(manual.url)
        await list.addRoot(root.url)
        #expect(Set(list.projects.map(\.name)) == Set(["repo-a", "repo-b", manual.url.lastPathComponent]))
        #expect(list.sections.map(\.title) == [root.url.lastPathComponent, "More Projects"])
        #expect(list.count(withStatus: "review") == 1)   // store opened
        #expect(list.recentProjects.map(\.name) == [manual.url.lastPathComponent])   // never opened ones are missing

        // Hiding persists across search and restart.
        let repoB = try #require(list.projects.first { $0.name == "repo-b" })
        list.remove(repoB)
        await list.discover()
        #expect(!list.projects.contains { $0.name == "repo-b" })
        let reopened = ProjectList(defaults: defaults)
        #expect(reopened.roots == list.roots)
        #expect(reopened.hiddenPaths.contains(repoB.path))

        // A new repo appears on the next search, a deleted one disappears.
        try root.write("repo-c/backlog/W-1-d.md", "---\nid: W-1\nstatus: open\n---\n")
        try FileManager.default.removeItem(at: root.url.appending(path: "repo-a"))
        await list.discover()
        #expect(Set(list.projects.compactMap { $0.origin == nil ? nil : $0.name }) == ["repo-c"])

        // Remove the project folder: its projects go, your own one stays.
        await list.removeRoot(try #require(list.roots.first))
        #expect(list.projects.map(\.name) == [manual.url.lastPathComponent])

        await list.unhideAll()
        #expect(list.hiddenPaths.isEmpty)
    }

    @Test func discoverIsThrottled() async {
        let list = ProjectList(projects: [], stores: [:], selectedPath: nil)
        await list.discover()
        let before = list.projects
        await list.discoverIfStale(now: .now.addingTimeInterval(5))
        #expect(list.projects == before)
    }
}
