import Foundation

/// Describes how a ticket system is structured: which columns exist, in which order and color,
/// where done and discarded tickets live, and which status changes Bosun may make.
///
/// A repo can bring its own schema in `backlog/board.yml` (see `BoardFile`). Otherwise `standard` applies.
nonisolated struct BoardSchema: Equatable, Sendable {
    nonisolated struct Column: Identifiable, Hashable, Sendable {
        /// The status value in the frontmatter, e.g. "in-progress".
        let id: String
        /// Can be renamed in Bosun, hence `var`. The status value `id` stays fixed.
        var title: String
        /// Name of an SF Symbol.
        let symbol: String
        /// Color name, e.g. "red". The view translates it into a color.
        var color = "gray"
        /// Starts collapsed (e.g. "On Hold").
        var collapsed = false
    }

    /// A status change Bosun allows via drag and drop. Instead of asking first, it offers "Undo" afterwards.
    nonisolated struct Transition: Hashable, Sendable {
        let from: String
        let to: String
    }

    var columns: [Column]
    /// Subfolder for done tickets, `nil` if the system has none.
    let doneFolder: String?
    /// Status whose tickets live in `doneFolder`.
    let doneStatus: String?
    /// Subfolder for discarded tickets (trash), `nil` if there is none.
    var trashFolder: String? = nil
    /// Files that are never tickets.
    let ignoredFileNames: Set<String>
    var transitions: [Transition]
    /// `true`: every change between known columns is allowed (`transitions: any` in board.yml).
    var allowsAnyTransition = false

    /// Catch-all column for statuses the schema doesn't know. It only appears if it has tickets.
    static let unknownColumn = Column(id: "__unknown", title: String(localized: "Unknown"), symbol: "questionmark.circle")

    /// Column for tickets in the trash folder, whatever their status. Appears if the schema has a `trashFolder`.
    static let trashColumn = Column(id: "__trash", title: String(localized: "Trash"), symbol: "trash", color: "gray", collapsed: true)

    /// Applies if a repo has no `board.yml`: seven columns, every change is allowed.
    static let standard = BoardSchema(
        columns: [
            Column(id: "blocked", title: String(localized: "Blocked"), symbol: "hand.raised", color: "red"),
            Column(id: "open", title: String(localized: "Open"), symbol: "circle", color: "green"),
            Column(id: "planned", title: String(localized: "Planned"), symbol: "list.bullet.clipboard", color: "yellow"),
            Column(id: "in-progress", title: String(localized: "In Progress"), symbol: "hammer", color: "blue"),
            Column(id: "review", title: "Review", symbol: "eye", color: "purple"),
            Column(id: "done", title: String(localized: "Done"), symbol: "checkmark.circle", color: "gray"),
            Column(id: "parked", title: String(localized: "On Hold"), symbol: "snowflake", color: "cyan", collapsed: true),
        ],
        doneFolder: "done",
        doneStatus: "done",
        trashFolder: "trash",
        ignoredFileNames: ["README.md"],
        transitions: [],
        allowsAnyTransition: true
    )

    /// Like `standard`, for repos without `board.yml` in which a `/ticket` command for Claude Code drives the status.
    /// By hand, only the changes the command leaves to the human are possible: approve, put back, accept.
    static let commandDriven: BoardSchema = {
        var schema = standard
        schema.allowsAnyTransition = false
        schema.transitions = [
            Transition(from: "blocked", to: "open"),
            Transition(from: "in-progress", to: "open"),
            Transition(from: "review", to: "done"),
            // On Hold: shelve and bring back
            Transition(from: "open", to: "parked"),
            Transition(from: "blocked", to: "parked"),
            Transition(from: "planned", to: "parked"),
            Transition(from: "parked", to: "open"),
        ]
        return schema
    }()

    /// The column for a status value. Unknown values end up in `unknownColumn`.
    func column(forStatus status: String) -> Column {
        columns.first { $0.id == status } ?? Self.unknownColumn
    }

    /// The allowed change, or `nil` if Bosun may not make it.
    func transition(from: String, to: String) -> Transition? {
        if allowsAnyTransition {
            let known = Set(columns.map(\.id))
            return from != to && known.contains(from) && known.contains(to) ? Transition(from: from, to: to) : nil
        }
        return transitions.first { $0.from == from && $0.to == to }
    }

    /// Where the file belongs with a new status. `nil` means: it stays where it is.
    func destinationFolder(forStatus status: String, ticket: Ticket, backlogURL: URL) -> URL? {
        guard let doneFolder, let doneStatus else { return nil }
        if status == doneStatus, !ticket.isInDoneFolder {
            return backlogURL.appending(path: doneFolder, directoryHint: .isDirectory)
        }
        if status != doneStatus, ticket.isInDoneFolder {
            return backlogURL
        }
        return nil
    }
}
