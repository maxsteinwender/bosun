import Foundation
import Testing
@testable import Bosun

@MainActor
struct ProjectListTests {
    private func freshDefaults() -> UserDefaults {
        let name = "bosun.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func addOpensSelectsAndAvoidsDuplicates() async throws {
        let repo = try TemporaryBacklog()
        try repo.write("backlog/X-1-a.md", "---\nid: X-1\nstatus: open\n---\n")
        let list = ProjectList(defaults: freshDefaults())

        await list.add(repo.url)          // repo chosen → backlog/ is used
        await list.add(repo.url.appending(path: "backlog"))

        #expect(list.projects.count == 1)
        #expect(list.projects.first?.url.lastPathComponent == "backlog")
        #expect(list.selected?.name == repo.url.lastPathComponent)
        #expect(list.selectedStore?.ticketCount == 1)
    }

    @Test func persistsProjectsButStartsOnStartPage() async throws {
        let defaults = freshDefaults()
        let a = try TemporaryBacklog()
        let b = try TemporaryBacklog()
        let first = ProjectList(defaults: defaults)
        await first.add(a.url)
        await first.add(b.url)

        let second = ProjectList(defaults: defaults)
        #expect(Set(second.projects.map(\.path)) == Set(first.projects.map(\.path)))
        #expect(first.selectedPath != nil)
        #expect(second.selectedPath == nil)   // start page
        #expect(second.recentProjects.first?.path == first.selectedPath)   // most recently opened first
    }

    @Test func removeDropsStoreAndShowsStartPage() async throws {
        let a = try TemporaryBacklog()
        let b = try TemporaryBacklog()
        let list = ProjectList(defaults: freshDefaults())
        await list.add(a.url)
        await list.add(b.url)
        let selected = try #require(list.selected)

        list.remove(selected)

        #expect(list.projects.count == 1)
        #expect(list.store(for: selected) == nil)
        #expect(list.selectedPath == nil)
    }

    @Test func migratesLegacyBacklogPath() async throws {
        let defaults = freshDefaults()
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\n---\n")
        defaults.set(folder.url.path(percentEncoded: false), forKey: ProjectList.legacyKey)

        let list = ProjectList(defaults: defaults)
        #expect(list.projects.count == 1)
        #expect(list.selectedPath == list.projects.first?.path)

        await list.openAll()
        #expect(list.selectedStore?.ticketCount == 1)
    }
}

@MainActor
struct MenuBarCountTests {
    @Test func countsAcrossProjectsOnlyForKnownColumns() {
        let list = PreviewData.projectList
        // acme preview: 2 in review, bosun preview: 1 in review.
        #expect(list.count(withStatus: "review") == 3)
        #expect(list.count(withStatus: "gibt-es-nicht") == 0)
        #expect(ProjectList(projects: [], stores: [:], selectedPath: nil).count(withStatus: "review") == 0)
    }
}

@MainActor
struct TestHostTests {
    /// The test host must not open the real projects under ~/Documents.
    @Test func testHostStartsWithoutRealProjects() {
        #expect(AppDelegate.isRunningTests)
    }
}

@MainActor
struct StartPageTests {
    @Test func recentProjectsAreNewestFirstAndStartResetsSelection() {
        let old = Project(path: "/p/a/backlog", lastOpened: .now.addingTimeInterval(-3600))
        let new = Project(path: "/p/b/backlog", lastOpened: .now)
        let list = ProjectList(projects: [old, new], stores: [:], selectedPath: old.path)
        #expect(list.recentProjects.map(\.path) == [new.path, old.path])
        list.showStart()
        #expect(list.selectedPath == nil)
        #expect(list.selected == nil)
    }

    @Test func storesAddedLaterAreObserved() async throws {
        let folder = try TemporaryBacklog()
        try folder.write("X-1-a.md", "---\nid: X-1\nstatus: review\n---\n")
        let path = folder.url.path(percentEncoded: false)
        let list = ProjectList(projects: [Project(path: path, lastOpened: .now)], stores: [:], selectedPath: path)
        let changed = Flag()
        withObservationTracking { _ = list.store(for: list.projects[0]) } onChange: { changed.isSet = true }
        await list.openAll()
        #expect(changed.isSet)
        #expect(list.selectedStore?.ticketCount == 1)
    }
}

/// Remembers whether a callback arrived. Only used in tests, so without thread safety.
final class Flag: @unchecked Sendable {
    var isSet = false
}

@MainActor
struct NavigationHistoryTests {
    @Test func backAndForwardLikeABrowser() {
        let a = Project(path: "/p/a/backlog", lastOpened: .now)
        let b = Project(path: "/p/b/backlog", lastOpened: .now)
        let list = ProjectList(projects: [a, b], stores: [:], selectedPath: nil)
        #expect(!list.canGoBack)

        list.select(a)
        list.showActivity()
        list.select(b)
        list.goBack()
        #expect(list.showsActivity)
        list.goBack()
        #expect(list.selectedPath == a.path)
        list.goBack()
        #expect(list.selectedPath == nil)   // start page
        #expect(!list.canGoBack)
        list.goForward()
        #expect(list.selectedPath == a.path)

        // A new path discards "forward".
        list.select(b)
        #expect(!list.canGoForward)
    }

    @Test func removedProjectsAreSkipped() {
        let a = Project(path: "/p/a/backlog", lastOpened: .now)
        let b = Project(path: "/p/b/backlog", lastOpened: .now)
        let list = ProjectList(projects: [a, b], stores: [:], selectedPath: nil)
        list.select(a)
        list.select(b)
        list.remove(a)   // the selection does not jump to a either
        list.goBack()
        #expect(list.selectedPath != a.path)
    }
}
