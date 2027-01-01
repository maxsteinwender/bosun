import Foundation
import Observation

/// A project in the sidebar: a backlog folder the user has opened.
nonisolated struct Project: Codable, Identifiable, Hashable, Sendable {
    /// Path of the backlog folder. Unique, therefore also the ID.
    let path: String
    /// `.distantPast` for discovered projects the user has never opened.
    var lastOpened: Date
    /// Project folder in which Bosun found the project. `nil`: added by hand.
    var origin: String?
    /// Added by hand, then also found in a project folder. Stays if that folder is removed from the settings.
    var addedByHand: Bool?

    var id: String { path }
    var url: URL { URL(filePath: path, directoryHint: .isDirectory) }
    var wasOpened: Bool { lastOpened > .distantPast }

    /// Name of the repo. For discovered projects the folder directly inside the project folder,
    /// otherwise the folder above `backlog/` (for `docs/backlog` and `docs/tickets` the one above `docs/`).
    var name: String {
        let components = URL(filePath: path).standardizedFileURL.pathComponents
        if let origin {
            let rootCount = URL(filePath: origin).standardizedFileURL.pathComponents.count
            if components.count > rootCount { return components[rootCount] }
        }
        if components.last == "tickets", components.count >= 3, components[components.count - 2] == "docs" {
            return components[components.count - 3]
        }
        guard components.last == "backlog", components.count >= 2 else { return components.last ?? path }
        let parent = components[components.count - 2]
        if parent == "docs", components.count >= 3 { return components[components.count - 3] }
        return parent
    }

    /// Paths without a trailing slash, so the same folder is never listed twice.
    static func normalize(_ path: String) -> String {
        let standardized = URL(filePath: path).standardizedFileURL.path(percentEncoded: false)
        return standardized.count > 1 && standardized.hasSuffix("/") ? String(standardized.dropLast()) : standardized
    }
}

/// All projects, the selected one, and one `BoardStore` with its own live updates per project.
/// The list survives restarts (JSON in the app settings).
@Observable
final class ProjectList {
    private(set) var projects: [Project] = []
    /// Folders in which Bosun looks for repos with a backlog itself.
    private(set) var roots: [String] = []
    /// Hidden discovered projects (paths).
    private(set) var hiddenPaths: Set<String> = []
    @ObservationIgnored private var lastDiscovery: Date?
    /// Selected project or "Activity". Empty at launch, then the window shows the start page.
    /// Every change goes into the history for back/forward.
    var selectedPath: String? {
        didSet {
            guard !isTraversingHistory, oldValue != selectedPath else { return }
            backStack.append(oldValue ?? Self.startTag)
            if backStack.count > Self.historyLimit { backStack.removeFirst() }
            forwardStack = []
        }
    }

    /// The welcome window is open: on first launch or via the Help menu.
    var showsWelcome = false

    /// Back/forward as in a browser: recently selected views (start page as `startTag`).
    private(set) var backStack: [String] = []
    private(set) var forwardStack: [String] = []
    @ObservationIgnored private var isTraversingHistory = false
    static let historyLimit = 50

    /// The banner about outside status changes, across all projects.
    private(set) var changeAlert: ChangeAlert?
    /// Receives every outside status change, e.g. for notifications.
    @ObservationIgnored var onExternalChanges: (@MainActor ([StatusChange]) -> Void)?

    /// One store per project path. Lives as long as the project is in the list.
    /// Observed: stores are only created after the first draw, and the window has to notice.
    private(set) var stores: [String: BoardStore] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let persists: Bool

    static let projectsKey = "projects"
    /// Project folders, JSON list of paths.
    static let rootsKey = "projectRoots"
    /// Discovered projects the user has hidden.
    static let hiddenKey = "hiddenProjects"
    /// Sidebar selection for the "Activity" view instead of a project.
    static let activityTag = "__activity"
    /// Settings as a page in the content area.
    static let settingsTag = "__settings"
    /// Help as a page in the content area, built like Settings.
    static let helpTag = "__help"
    /// Sidebar selection for the start page (equivalent to `selectedPath == nil`).
    static let startTag = "__start"
    /// Formerly the remembered selected project. Now only set when migrating from v0.2, see `load`.
    static let selectedKey = "selectedProject"
    /// Old key from v0.1/v0.2: a single backlog path.
    static let legacyKey = "backlogPath"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.persists = true
        load()
    }

    /// For previews and tests: fixed projects with ready-made stores, nothing is saved.
    init(projects: [Project], stores: [String: BoardStore], selectedPath: String?, roots: [String] = []) {
        self.defaults = .standard
        self.persists = false
        self.roots = roots
        self.projects = projects
        self.stores = stores
        self.selectedPath = selectedPath
    }

    var selected: Project? { projects.first { $0.path == selectedPath } }

    /// Recently opened projects first, for the start page. Never-opened discovered ones are left out.
    var recentProjects: [Project] {
        projects.filter(\.wasOpened).sorted { $0.lastOpened > $1.lastOpened }
    }

    /// Sidebar sections: one per project folder, then the manually added projects.
    var sections: [(title: String, projects: [Project])] {
        let byName: (Project, Project) -> Bool = { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let names = roots.map { URL(filePath: $0).lastPathComponent }
        var result = roots.map { root in
            let url = URL(filePath: root)
            // Two project folders with the same name: the parent folder tells them apart.
            let isUnique = names.count { $0 == url.lastPathComponent } == 1
            let title = isUnique ? url.lastPathComponent : "\(url.deletingLastPathComponent().lastPathComponent)/\(url.lastPathComponent)"
            return (title: title, projects: projects.filter { $0.origin == root }.sorted(by: byName))
        }
        let manual = projects.filter { $0.origin == nil || !roots.contains($0.origin!) }.sorted(by: byName)
        if !manual.isEmpty || roots.isEmpty {
            result.append((title: roots.isEmpty ? String(localized: "Projects") : String(localized: "More Projects"), projects: manual))
        }
        return result
    }

    var canGoBack: Bool { backStack.contains(where: isReachable) }
    var canGoForward: Bool { forwardStack.contains(where: isReachable) }

    func goBack() {
        traverse(from: &backStack, to: &forwardStack)
    }

    func goForward() {
        traverse(from: &forwardStack, to: &backStack)
    }

    /// Jumps to the last entry that still exists; removed projects are skipped.
    private func traverse(from source: inout [String], to target: inout [String]) {
        while let entry = source.popLast() {
            guard isReachable(entry) else { continue }
            target.append(selectedPath ?? Self.startTag)
            isTraversingHistory = true
            selectedPath = entry == Self.startTag ? nil : entry
            isTraversingHistory = false
            if let index = projects.firstIndex(where: { $0.path == selectedPath }) {
                projects[index].lastOpened = .now
                save()
            }
            return
        }
    }

    private func isReachable(_ entry: String) -> Bool {
        [Self.startTag, Self.activityTag, Self.settingsTag, Self.helpTag].contains(entry) || projects.contains { $0.path == entry }
    }

    /// Back to the start page.
    func showStart() {
        selectedPath = nil
    }
    var showsActivity: Bool { selectedPath == Self.activityTag }
    var showsSettings: Bool { selectedPath == Self.settingsTag }
    var showsHelp: Bool { selectedPath == Self.helpTag }

    func showHelp() {
        selectedPath = Self.helpTag
    }

    func showSettings() {
        selectedPath = Self.settingsTag
    }

    func showActivity() {
        selectedPath = Self.activityTag
    }

    /// Status changes of all projects (or just one), newest first.
    func activity(projectPath: String? = nil) -> [StatusChange] {
        projects
            .filter { projectPath == nil || $0.path == projectPath }
            .flatMap { project in
                (stores[project.path]?.history ?? []).map { change in
                    var change = change
                    change.projectPath = project.path
                    return change
                }
            }
            .sorted { $0.date > $1.date }
    }

    /// Re-reads the Git history of every project where something has moved.
    func refreshHistories() async {
        await withTaskGroup { group in
            for store in stores.values {
                group.addTask { await store.refreshHistory() }
            }
        }
    }
    var selectedStore: BoardStore? { selectedPath.flatMap { stores[$0] } }

    func store(for project: Project) -> BoardStore? { stores[project.path] }

    /// Opens all projects (scan + watcher). Call at app launch.
    func openAll() async {
        for project in projects where stores[project.path] == nil {
            stores[project.path] = makeStore(for: project.path)
        }
        await withTaskGroup { group in
            for project in projects {
                guard let store = stores[project.path], store.backlogURL == nil else { continue }
                group.addTask { await store.open(project.url) }
            }
        }
    }

    /// Adds a project (or just selects it if it is already there) and opens it.
    func add(_ url: URL) async {
        let resolved = await BacklogScanner.resolveBacklogFolderInBackground(url)
        let path = Project.normalize(resolved.path(percentEncoded: false))
        hiddenPaths.remove(path)
        if let index = projects.firstIndex(where: { $0.path == path }) {
            projects[index].lastOpened = .now
        } else {
            projects.append(Project(path: path, lastOpened: .now))
            projects.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            let store = makeStore(for: path)
            stores[path] = store
            await store.open(resolved)
        }
        selectedPath = path
        save()
    }

    /// Removes a project. Discovered ones stay hidden, otherwise the next search would bring them back.
    func remove(_ project: Project) {
        if project.origin != nil { hiddenPaths.insert(project.path) }
        projects.removeAll { $0.path == project.path }
        stores[project.path] = nil   // store and watcher go away with it
        if selectedPath == project.path { selectedPath = nil }
        save()
    }

    /// A project without a backlog now has one elsewhere, usually `repo/backlog` instead of `repo`.
    /// The entry keeps its position, origin and "last opened", but gets the new path and a new store.
    /// If the new path is already listed, only the old entry disappears.
    func relocate(from oldPath: String, to newURL: URL) async {
        let newPath = Project.normalize(newURL.path(percentEncoded: false))
        guard newPath != oldPath, let index = projects.firstIndex(where: { $0.path == oldPath }) else { return }
        let old = projects[index]
        stores[oldPath] = nil   // store and watcher of the repo folder go away with it
        let isNew = !projects.contains { $0.path == newPath }
        if isNew {
            projects[index] = Project(path: newPath, lastOpened: old.lastOpened, origin: old.origin, addedByHand: old.addedByHand)
            stores[newPath] = makeStore(for: newPath)
        } else {
            projects.remove(at: index)
        }
        if selectedPath == oldPath { selectedPath = newPath }
        save()
        if isNew { await stores[newPath]?.open(newURL) }
    }

    func select(_ project: Project) {
        // Look up by path: "last opened" may have changed since it was passed in.
        guard let index = projects.firstIndex(where: { $0.path == project.path }) else { return }
        projects[index].lastOpened = .now
        selectedPath = project.path
        save()
    }

    /// Tickets with this status across all projects, e.g. for the menu bar icon.
    func count(withStatus status: String) -> Int {
        projects.compactMap { stores[$0.path] }.reduce(0) { $0 + $1.tickets(withStatus: status).count }
    }

    /// Selects the project and has its board select the card.
    func reveal(projectPath: String, fileName: String) {
        guard let project = projects.first(where: { $0.path == projectPath }) else { return }
        select(project)
        stores[projectPath]?.requestedSelection = fileName
    }

    // MARK: Project folders

    func addRoot(_ url: URL) async {
        let root = Project.normalize(url.path(percentEncoded: false))
        guard !roots.contains(root) else { return }
        roots.append(root)
        save()
        await discover()
    }

    func removeRoot(_ root: String) async {
        roots.removeAll { $0 == root }
        save()
        await discover()
    }

    func unhideAll() async {
        hiddenPaths = []
        save()
        await discover()
    }

    /// Searches all project folders for repos with a backlog and reconciles the list:
    /// new ones are added, vanished ones removed, hidden ones stay away, manually added ones stay.
    func discover() async {
        lastDiscovery = .now
        let found = await ProjectDiscovery.findInBackground(in: roots)
        apply(found: found)
        await openAll()
    }

    /// Like `discover`, but at most every 30 s (e.g. when Bosun comes to the front).
    func discoverIfStale(now: Date = .now) async {
        if let lastDiscovery, now.timeIntervalSince(lastDiscovery) < 30 { return }
        await discover()
    }

    /// Reconciles the project list with a search result. Opens nothing, see `discover`.
    func apply(found: [ProjectDiscovery.Found]) {
        var foundByPath: [String: String] = [:]
        for item in found where !hiddenPaths.contains(Project.normalize(item.backlogPath)) {
            foundByPath[Project.normalize(item.backlogPath)] = item.root
        }
        // Discovered projects that are gone (folder deleted or project folder removed) disappear.
        for project in projects where project.origin != nil && foundByPath[project.path] == nil {
            if project.addedByHand == true, let index = projects.firstIndex(of: project) {
                projects[index].origin = nil
                continue
            }
            projects.removeAll { $0.path == project.path }
            stores[project.path] = nil
            if selectedPath == project.path { selectedPath = nil }
        }
        for (path, root) in foundByPath {
            if let index = projects.firstIndex(where: { $0.path == path }) {
                if projects[index].origin == nil { projects[index].addedByHand = true }
                projects[index].origin = root
            } else {
                projects.append(Project(path: path, lastOpened: .distantPast, origin: root))
            }
        }
        save()
    }

    /// Checks in all projects whether Claude is working right now.
    func refreshClaudeActivity(enabled: Bool) async {
        await withTaskGroup { group in
            for store in stores.values {
                group.addTask { await store.refreshClaudeActivity(enabled: enabled) }
            }
        }
    }

    /// A push failed: notice in every project of this repo.
    func pushFailed(root: String, reason: String) {
        for store in stores.values where store.repoRoot.map(PushQueue.key) == root {
            store.notice = Notice(kind: .warning, text: String(localized: "Push failed (\(reason)). Your changes are committed locally, Bosun will try again shortly."))
        }
    }

    /// The remote rejected a push because it is ahead: pull in every project of this repo.
    func pushRejected(root: String) {
        for store in stores.values where store.repoRoot.map(PushQueue.key) == root {
            Task { await store.syncWithRemote(.pushRejected) }
        }
    }

    /// Syncs all projects with their remote. `activation` and `background` at most once a minute.
    func syncAllWithRemote(_ trigger: BoardStore.SyncTrigger) async {
        await withTaskGroup { group in
            for store in stores.values {
                group.addTask { await store.syncWithRemote(trigger) }
            }
        }
    }

    // MARK: Outside changes

    /// Accepts status changes from a project. If they arrive shortly after the last ones, the existing banner grows.
    func receive(_ changes: [StatusChange], fromProject path: String, now: Date = .now) {
        let stamped = changes.map { change in
            var change = change
            change.projectPath = path
            return change
        }
        if var alert = changeAlert, now.timeIntervalSince(alert.updated) < ChangeAlert.mergeWindow {
            alert.changes += stamped
            alert.updated = now
            changeAlert = alert
        } else {
            changeAlert = ChangeAlert(changes: stamped, updated: now)
        }
        onExternalChanges?(stamped)
    }

    func dismissChangeAlert(_ id: ChangeAlert.ID) {
        if changeAlert?.id == id { changeAlert = nil }
    }

    func project(atPath path: String) -> Project? {
        projects.first { $0.path == path }
    }

    private func makeStore(for path: String) -> BoardStore {
        let store = BoardStore()
        store.onExternalChanges = { [weak self] changes in
            self?.receive(changes, fromProject: path)
        }
        store.onRelocated = { [weak self] url in
            Task { await self?.relocate(from: path, to: url) }
        }
        return store
    }

    // MARK: Persistence

    private func load() {
        if let data = defaults.data(forKey: Self.rootsKey), let saved = try? JSONDecoder().decode([String].self, from: data) {
            roots = saved
        }
        hiddenPaths = Set(defaults.stringArray(forKey: Self.hiddenKey) ?? [])
        if let data = defaults.data(forKey: Self.projectsKey),
           let saved = try? JSONDecoder().decode([Project].self, from: data) {
            // Older versions sometimes saved paths with a trailing slash.
            var seen: Set<String> = []
            projects = saved.compactMap { project in
                let path = Project.normalize(project.path)
                guard seen.insert(path).inserted else { return nil }
                return Project(path: path, lastOpened: project.lastOpened, origin: project.origin, addedByHand: project.addedByHand)
            }
        } else if let legacy = defaults.string(forKey: Self.legacyKey), !legacy.isEmpty {
            // Migration from v0.2: the one remembered folder becomes the first project.
            let path = Project.normalize(legacy)
            projects = [Project(path: path, lastOpened: .now)]
            selectedPath = path
            save()
        }
    }

    private func save() {
        guard persists, let data = try? JSONEncoder().encode(projects) else { return }
        defaults.set(data, forKey: Self.projectsKey)
        if let rootsData = try? JSONEncoder().encode(roots) { defaults.set(rootsData, forKey: Self.rootsKey) }
        defaults.set(hiddenPaths.sorted(), forKey: Self.hiddenKey)
    }
}
