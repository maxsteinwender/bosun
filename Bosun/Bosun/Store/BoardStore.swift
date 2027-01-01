import Foundation
import Observation
import OSLog

/// The state of one board: which folder, which tickets, which problems.
/// Views read from it and redraw automatically when something changes.
@Observable
final class BoardStore {
    /// Applies to the opened folder. Comes from its `board.yml`, else `fallbackSchema`.
    /// Without the custom column names set in Bosun (use `schema` for those).
    private(set) var baseSchema: BoardSchema
    /// Custom column names and hidden columns, stored only in Bosun. Saved on change.
    var columnCustomization = ColumnCustomization() {
        didSet {
            guard columnCustomization != oldValue, let key = customizationKey else { return }
            ColumnCustomization.save(columnCustomization, for: key)
        }
    }
    /// The schema as Bosun shows it: with the custom column names. Status values stay those of the repo.
    var schema: BoardSchema { baseSchema.renamingColumns(columnCustomization.titles) }
    /// The project's column customizations and order are stored under this key.
    var customizationKey: String? { backlogURL?.path(percentEncoded: false) }
    @ObservationIgnored private let fallbackSchema: BoardSchema

    private(set) var backlogURL: URL?
    private(set) var issues: [LoadIssue] = []
    /// Template for "New Ticket" from the backlog's README. Determines which fields the dialog shows.
    private(set) var ticketTemplate: TicketTemplate = .standard
    /// Error while reading the whole folder, e.g. when it was deleted.
    private(set) var folderError: String?
    private(set) var isLoading = false
    private(set) var lastLoaded: Date?
    /// No backlog has been set up in the folder yet. Then there is no board, no read errors
    /// and no Git sync, just the setup page.
    private(set) var needsSetup = false
    /// A repo that was not set up now has a backlog elsewhere (`repo/backlog`). The project list
    /// then swaps the entry.
    @ObservationIgnored var onRelocated: (@MainActor (URL) -> Void)?

    /// Where "Set Up Backlog…" creates the templates: the repo folder. For an empty `backlog/`, the folder above it.
    var setupFolder: URL? {
        guard let backlogURL else { return nil }
        return backlogURL.lastPathComponent == "backlog" ? backlogURL.deletingLastPathComponent() : backlogURL
    }

    /// Tickets, already grouped by column and sorted (key: `Column.id`).
    private(set) var ticketsByColumn: [String: [Ticket]] = [:]
    private(set) var ticketCount = 0
    /// Who is waiting for whom, from `blocked_by`.
    private(set) var dependencies = Dependencies.none
    /// IDs that occur more than once.
    private(set) var duplicateIDs: [DuplicateTicketID] = []

    /// Tickets Bosun is writing to right now. Their cards are locked meanwhile.
    var pendingTicketIDs: Set<Ticket.ID> = []
    /// Feedback on the last change, at the bottom of the window.
    var notice: Notice?
    /// The last change, as long as it can be undone.
    var lastChange: UndoableChange?
    /// File name of a card the board should select (click on a banner, notification or the menu bar).
    var requestedSelection: String?

    /// Called after every scan with the status changes that did not come from Bosun itself.
    @ObservationIgnored var onExternalChanges: (@MainActor ([StatusChange]) -> Void)?
    /// Files Bosun is writing to itself. Their changes are not outside changes.
    @ObservationIgnored var ownWrites: Set<String> = []

    /// Status changes from the Git history, newest first.
    private(set) var history: [StatusChange] = []
    @ObservationIgnored private var historyHead: String?
    @ObservationIgnored private var historyTask: Task<Void, Never>?

    /// Pushes commits in the background. Tests pass their own queue with a short delay.
    @ObservationIgnored var pushQueue: PushQueue = .shared
    /// Root of the Git repo that contains the backlog. `nil` without Git.
    private(set) var repoRoot: URL?

    // MARK: Sync with the remote, logic in `BoardStore+Remote`

    /// Where the repo pushes to. `nil` without Git or a remote.
    var remoteHost: RemoteHost?
    /// What the last sync found.
    var remoteState = RemoteState.unknown
    /// The user clicked "Update" and Bosun is still working on it.
    var isUpdatingFromRemote = false
    /// Last successful fetch.
    var lastRemoteCheck: Date?
    /// Tickets pulled from the remote that the user has not opened yet (file names). Their cards show "New".
    var newFromRemote: Set<String> = []
    /// Last attempt, successful or not. Throttles the sync when Bosun comes to the front.
    @ObservationIgnored var lastRemoteAttempt: Date?
    /// Sync right away on opening. Tests turn this off and sync themselves.
    @ObservationIgnored var syncsOnOpen = true
    /// For tests: the "Pull new tickets automatically" setting, independent of the app settings.
    @ObservationIgnored var autoPullOverride: Bool?

    /// Is Claude working in this project right now, and on which ticket?
    private(set) var claudeActivity = ClaudeActivity.Snapshot.idle

    /// Looks into Claude's transcripts. Changes the state only if something has changed.
    func refreshClaudeActivity(enabled: Bool = true) async {
        guard enabled, !needsSetup, let root = repoRoot ?? backlogURL?.deletingLastPathComponent() else {
            if claudeActivity != .idle { claudeActivity = .idle }
            return
        }
        let inProgress = Set(tickets(withStatus: "in-progress").map(\.ticketID))
        let snapshot = await ClaudeActivity.scanInBackground(repoRoot: root, inProgress: inProgress)
        if snapshot != claudeActivity { claudeActivity = snapshot }
    }

    /// Previews only: Claude is "working" on this ticket.
    func previewClaudeActivity(_ snapshot: ClaudeActivity.Snapshot) {
        claudeActivity = snapshot
    }

    /// Push state of this project, for the sidebar.
    var pushState: PushQueue.State { pushQueue.state(for: repoRoot) }

    /// Git root, push and sync have already been started for the opened folder.
    @ObservationIgnored private var didConnectRepo = false
    /// Watches the folder. Not part of the UI state, so excluded from observation.
    @ObservationIgnored private var watcher: FolderWatcher?
    /// The running load pass. There is never more than one.
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    /// Number of the latest request to `reload()`.
    @ObservationIgnored private var requestedScans = 0
    /// Everything up to this request number has been scanned: the scan for it started after the request.
    @ObservationIgnored private var finishedScans = 0

    init(schema: BoardSchema = .standard) {
        self.baseSchema = schema
        self.fallbackSchema = schema
    }

    /// For previews and tests: a board with fixed tickets, without a file system.
    init(
        schema: BoardSchema = .standard, backlogURL: URL?, tickets: [Ticket], issues: [LoadIssue] = [],
        pendingTicketIDs: Set<Ticket.ID> = [], notice: Notice? = nil, needsSetup: Bool = false,
        template: TicketTemplate = .standard
    ) {
        self.needsSetup = needsSetup
        self.ticketTemplate = template
        self.baseSchema = schema
        self.fallbackSchema = schema
        self.backlogURL = backlogURL
        self.issues = issues
        self.pendingTicketIDs = pendingTicketIDs
        self.notice = notice
        self.lastLoaded = backlogURL == nil ? nil : .now
        apply(tickets: tickets)
    }

    /// All columns of the schema, plus "Unknown" if there are tickets with an unknown status,
    /// plus "Trash" if the schema has a trash folder.
    var visibleColumns: [BoardSchema.Column] {
        let unknown = BoardSchema.unknownColumn
        var columns = schema.columns
        if !(ticketsByColumn[unknown.id] ?? []).isEmpty { columns.append(unknown) }
        if schema.trashFolder != nil { columns.append(BoardSchema.trashColumn) }
        return columns
    }

    func tickets(in column: BoardSchema.Column) -> [Ticket] {
        ticketsByColumn[column.id] ?? []
    }

    /// Tickets with exactly this status. Empty if the schema has no such column.
    func tickets(withStatus status: String) -> [Ticket] {
        guard schema.columns.contains(where: { $0.id == status }) else { return [] }
        return ticketsByColumn[status] ?? []
    }

    /// Finds a ticket by its file path. If the file was only moved (e.g. to `done/`),
    /// it is found again by its file name.
    func ticket(withID id: Ticket.ID?) -> Ticket? {
        guard let id else { return nil }
        let all = ticketsByColumn.values.lazy.flatMap { $0 }
        return all.first { $0.id == id } ?? all.first { $0.fileURL.lastPathComponent == id.lastPathComponent }
    }

    /// Opens a backlog folder (or a repo with a `backlog/` subfolder) and reads it.
    func open(_ url: URL) async {
        let resolved = await BacklogScanner.resolveBacklogFolderInBackground(url)
        backlogURL = resolved
        didConnectRepo = false
        if let customizationKey { columnCustomization = ColumnCustomization.load(for: customizationKey) }
        watcher = FolderWatcher(url: resolved) { [weak self] in
            Task { await self?.reload() }
        }
        newFromRemote = NewTicketMarks.load(for: resolved.path(percentEncoded: false))
        await reload()
        pruneNewFromRemote()
        await connectRepo()
    }

    /// Finds the Git root, pushes leftover commits and syncs with the remote. Only once the backlog
    /// is set up. Once a repo is found, later calls do nothing.
    func connectRepo() async {
        guard !needsSetup, !didConnectRepo, let backlogURL else { return }
        didConnectRepo = true
        // Commits that are not on the remote yet (e.g. after an error or a restart) go out now.
        repoRoot = await Self.repoRootInBackground(backlogURL)
        guard let repoRoot else {
            didConnectRepo = false
            return
        }
        remoteHost = await Self.remoteHostInBackground(repoRoot)
        Task { await pushQueue.pushIfAhead(repoRoot) }
        // Check right away whether there is something new on the remote.
        if syncsOnOpen { Task { await syncWithRemote(.open) } }
    }

    /// Reads the current folder again from scratch.
    ///
    /// If a scan is already running, exactly one more scan follows it, and this call waits for that one.
    /// So whoever calls `await reload()` is guaranteed to see the state after their request.
    ///
    /// Every request gets a number. The call waits until a scan has finished that started after this request.
    /// Without that, a request could get lost if it arrived exactly between the end of a scan and the cleanup.
    func reload() async {
        requestedScans += 1
        let mine = requestedScans
        while finishedScans < mine {
            if let running = reloadTask {
                await running.value
            } else {
                let task = Task { await runScans() }
                reloadTask = task
                isLoading = true
                await task.value
            }
        }
    }

    /// Scans as long as there are requests no scan covers yet. Cleans up in the same step
    /// in which it last checked for requests, so no request can slip through in between.
    private func runScans() async {
        while finishedScans < requestedScans {
            let covering = requestedScans
            await scanOnce()
            finishedScans = max(finishedScans, covering)
        }
        reloadTask = nil
        isLoading = false
    }

    private func scanOnce() async {
        guard let backlogURL else { return }
        do {
            let result = try await BacklogScanner.loadInBackground(backlogURL: backlogURL, schema: fallbackSchema)
            // If another folder has been opened meanwhile, this result no longer belongs on the board.
            guard backlogURL == self.backlogURL else { return }
            if result.needsSetup {
                showSetup(result)
                return
            }
            let wasWaitingForSetup = needsSetup
            needsSetup = false
            // On first load, after a read error and right after setup there is no previous state.
            let previous = lastLoaded == nil || folderError != nil || wasWaitingForSetup ? nil : Array(ticketsByColumn.values.joined())
            baseSchema = result.schema
            ticketTemplate = result.template
            apply(tickets: result.tickets)
            if let previous {
                let changes = StatusChange.diff(old: previous, new: result.tickets, schema: schema, ignoring: ownWrites)
                if !changes.isEmpty {
                    Self.log.notice("Changed from outside: \(changes.map(\.summary).joined(separator: ", "), privacy: .public)")
                    onExternalChanges?(changes)
                }
            }
            issues = result.issues.sorted { $0.fileURL.lastPathComponent < $1.fileURL.lastPathComponent }
            folderError = nil
            refreshHistoryInBackground()
            if wasWaitingForSetup { Task { await connectRepo() } }
            let counts = visibleColumns.map { "\($0.title) \(tickets(in: $0).count)" }.joined(separator: " · ")
            Self.log.notice("Loaded: \(self.ticketCount) tickets, \(result.issues.count) issues, \(result.tickets.filter { $0.parseWarning != nil }.count) with warnings, \(self.doneTickets(in: .week).count) done in 7 days | \(counts)")
        } catch {
            guard backlogURL == self.backlogURL else { return }
            apply(tickets: [])
            issues = []
            folderError = String(localized: "The folder \(backlogURL.lastPathComponent) is not readable: \(error.localizedDescription)")
        }
        lastLoaded = .now
    }

    /// No backlog yet: an empty board without read errors. If the repo now has a `backlog/`, the project list is told.
    private func showSetup(_ result: ScanResult) {
        needsSetup = true
        baseSchema = result.schema
        apply(tickets: [])
        issues = []
        folderError = nil
        lastLoaded = .now
        if let moved = result.relocatedBacklog { onRelocated?(moved) }
    }

    /// Reads the Git history again if `HEAD` has moved. If a pass is already running, waits for it.
    func refreshHistory() async {
        if let running = historyTask {
            await running.value
            return
        }
        guard !needsSetup, let backlogURL else { return }
        let task = Task {
            if let result = await StatusHistory.loadInBackground(backlogURL: backlogURL, schema: schema, knownHead: historyHead),
               backlogURL == self.backlogURL {
                history = result.changes
                historyHead = result.head
            }
        }
        historyTask = task
        await task.value
        historyTask = nil
    }

    /// Previews only: set a fixed history.
    func previewHistory(_ changes: [StatusChange]) {
        history = changes
    }

    /// After a scan: update the history without making the reload wait for it.
    private func refreshHistoryInBackground() {
        Task { await refreshHistory() }
    }

    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    static func repoRootInBackground(_ url: URL) async -> URL? {
        await Blocking.run { GitClient.repoRoot(for: url) }
    }

    static func remoteHostInBackground(_ root: URL) async -> RemoteHost? {
        await Blocking.run { GitClient.remoteURL(in: root).flatMap(RemoteHost.parse) }
    }

    static let log = Logger(subsystem: "com.maxsteinwender.Bosun", category: "BoardStore")

    private func apply(tickets: [Ticket]) {
        let doneStatus = schema.doneStatus
        ticketsByColumn = Dictionary(grouping: tickets) { ticket in
            ticket.isInTrash ? BoardSchema.trashColumn.id : schema.column(forStatus: ticket.status).id
        }
            .reduce(into: [:]) { result, entry in
                result[entry.key] = entry.value.sorted(by: entry.key == doneStatus ? Self.doneOrder : Self.boardOrder)
            }
        ticketCount = tickets.count
        dependencies = Dependencies(tickets: tickets) { $0.status == doneStatus || $0.isInDoneFolder }
        duplicateIDs = DuplicateTicketID.find(in: tickets)
    }

    /// Done: most recently finished first, those without a date last, then by ID.
    static func doneOrder(_ lhs: Ticket, _ rhs: Ticket) -> Bool {
        switch (lhs.doneDate, rhs.doneDate) {
        case let (left?, right?) where left != right: return left > right
        case (.some, nil): return true
        case (nil, .some): return false
        default: return lhs.ticketID.localizedStandardCompare(rhs.ticketID) == .orderedAscending
        }
    }

    /// Where `ticket` would end up in `column`, measured against the tickets shown there.
    /// Used for the gap while dragging. Done sorts by date, so the new ticket would be the newest.
    func insertionIndex(for ticket: Ticket, into column: BoardSchema.Column, among visible: [Ticket]) -> Int {
        var moved = ticket
        moved.status = column.id
        let isDone = column.id == schema.doneStatus
        if isDone { moved.doneDate = .now }
        let order = isDone ? Self.doneOrder : Self.boardOrder
        let others = visible.filter { $0.id != ticket.id }
        return others.firstIndex { order(moved, $0) } ?? others.count
    }

    /// Done tickets within the period, already sorted by date.
    func doneTickets(in window: DoneWindow, now: Date = .now) -> [Ticket] {
        guard let doneStatus = schema.doneStatus else { return [] }
        return (ticketsByColumn[doneStatus] ?? []).filter { window.includes($0.doneDate, now: now) }
    }

    /// Urgent first, those without severity last, then by ID ("APP-9" before "APP-10").
    static func boardOrder(_ lhs: Ticket, _ rhs: Ticket) -> Bool {
        let left = lhs.severity?.rank ?? Int.max
        let right = rhs.severity?.rank ?? Int.max
        if left != right { return left < right }
        return lhs.ticketID.localizedStandardCompare(rhs.ticketID) == .orderedAscending
    }
}
