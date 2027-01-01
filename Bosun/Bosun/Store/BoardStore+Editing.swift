import Foundation
import OSLog

/// Feedback after a change: success, notice or error.
nonisolated struct Notice: Identifiable, Equatable, Sendable {
    enum Kind: Sendable {
        case success, warning, error
    }

    let id = UUID()
    let kind: Kind
    let text: String
    /// Shows an "Undo" button for the last change.
    var offersUndo = false
}

/// What is needed to take back the last change.
nonisolated struct UndoableChange: Equatable, Sendable {
    let ticketID: String
    /// File name, used to find the ticket again after a move.
    let fileName: String
    /// `nil` for a pure move (to the trash or back).
    let field: String?
    let oldValue: String
    let newValue: String
    /// Folder before the change. If the file is elsewhere afterwards, undo moves it back.
    let originalFolder: URL
}

/// Changing status and severity. Every change: write the file, commit, push, reload.
extension BoardStore {
    /// The allowed transition for this ticket into this column, or `nil`.
    func transition(for ticket: Ticket, to column: BoardSchema.Column) -> BoardSchema.Transition? {
        schema.transition(from: ticket.status, to: column.id)
    }

    func move(_ ticket: Ticket, to status: String) async {
        guard let backlogURL, schema.transition(from: ticket.status, to: status) != nil else { return }
        await perform(
            on: ticket,
            field: "status",
            oldValue: ticket.status,
            value: status,
            moveTo: schema.destinationFolder(forStatus: status, ticket: ticket, backlogURL: backlogURL),
            commitMessage: "\(ticket.ticketID): status \(ticket.status) → \(status) (Bosun)",
            summary: "\(ticket.ticketID) → \(schema.column(forStatus: status).title)"
        )
    }

    func setSeverity(_ severity: Severity, for ticket: Ticket) async {
        guard ticket.severity != severity else { return }
        let value = severity.fileValue(ticket.severityValue.flatMap(Severity.Wording.init) ?? severityWording)
        await perform(
            on: ticket,
            field: "severity",
            oldValue: ticket.severity == nil ? nil : ticket.severityValue,
            value: value,
            moveTo: nil,
            commitMessage: "\(ticket.ticketID): severity \(ticket.severityValue ?? "–") → \(value) (Bosun)",
            summary: "\(ticket.ticketID): Severity \(severity.label)"
        )
    }

    /// Takes back the last change, as a commit of its own. The schema's transition rules do not apply here.
    func undoLastChange() async {
        guard let change = lastChange, let backlogURL else { return }
        lastChange = nil

        let all = ticketsByColumn.values.flatMap { $0 }
        guard let current = all.first(where: { $0.fileURL.lastPathComponent == change.fileName }) else {
            notice = Notice(kind: .warning, text: String(localized: "\(change.ticketID) no longer exists. Nothing was undone."))
            return
        }
        let currentValue: String? = switch change.field {
        case "status": current.status
        case "severity": current.severityValue
        default: change.newValue   // pure move: there is no value to compare
        }
        guard currentValue == change.newValue else {
            notice = Notice(kind: .warning, text: String(localized: "\(change.ticketID) has changed in the meantime. Nothing was undone."))
            return
        }

        var destination: URL?
        if current.fileURL.deletingLastPathComponent().standardizedFileURL != change.originalFolder.standardizedFileURL {
            destination = change.originalFolder
        } else if change.field == "status" {
            destination = schema.destinationFolder(forStatus: change.oldValue, ticket: current, backlogURL: backlogURL)
        }

        guard let field = change.field else {
            // Undoing a move to the trash or a restore: just move the file back.
            await perform(
                on: current,
                field: nil,
                oldValue: nil,
                value: "",
                moveTo: change.originalFolder,
                commitMessage: String(localized: "\(change.ticketID): move undone (Bosun, undo)"),
                summary: String(localized: "Undone: \(change.ticketID) is back in its place")
            )
            return
        }
        let title = field == "status"
            ? schema.column(forStatus: change.oldValue).title
            : Severity(fileValue: change.oldValue)?.label ?? change.oldValue
        await perform(
            on: current,
            field: field,
            oldValue: nil,
            value: change.oldValue,
            moveTo: destination,
            commitMessage: String(localized: "\(change.ticketID): \(field) \(change.newValue) → \(change.oldValue) (Bosun, undo)"),
            summary: String(localized: "Undone: \(change.ticketID) is back to \(title)")
        )
    }

    /// Moves the ticket into the trash folder. Status and content stay as they are.
    func moveToTrash(_ ticket: Ticket) async {
        guard let backlogURL, let trashFolder = schema.trashFolder, !ticket.isInTrash else { return }
        await perform(
            on: ticket,
            field: nil,
            oldValue: "",
            value: "",
            moveTo: backlogURL.appending(path: trashFolder, directoryHint: .isDirectory),
            commitMessage: String(localized: "\(ticket.ticketID): moved to trash (Bosun)"),
            summary: String(localized: "\(ticket.ticketID) → Trash")
        )
    }

    /// Takes a ticket out of the trash and puts it where its status says it belongs.
    func restoreFromTrash(_ ticket: Ticket) async {
        guard let backlogURL, ticket.isInTrash else { return }
        var destination = backlogURL
        if ticket.status == schema.doneStatus, let doneFolder = schema.doneFolder {
            destination = backlogURL.appending(path: doneFolder, directoryHint: .isDirectory)
        }
        await perform(
            on: ticket,
            field: nil,
            oldValue: "",
            value: "",
            moveTo: destination,
            commitMessage: String(localized: "\(ticket.ticketID): restored from trash (Bosun)"),
            summary: String(localized: "\(ticket.ticketID) restored to \(schema.column(forStatus: ticket.status).title)")
        )
    }

    func dismissNotice(_ id: Notice.ID) {
        if notice?.id == id { notice = nil }
    }

    /// Quotes the values that YAML fails on. One step with its own commit per field,
    /// the same way as status and severity. Cannot be undone: `setField` would quote the old value
    /// again, and bringing back a broken line makes no sense.
    func repairFrontmatter(_ ticket: Ticket) async {
        var current = ticket
        // At most as many steps as there are fields: after each step the file is reloaded and checked again.
        for _ in 0..<(ticket.repair?.fields.count ?? 0) {
            guard let field = current.repair?.fields.first else { break }
            await perform(
                on: current,
                field: field.key,
                oldValue: nil,
                value: field.value,
                moveTo: nil,
                commitMessage: String(localized: "\(current.ticketID): put \(field.key) in quotes (Bosun)"),
                summary: String(localized: "\(current.ticketID): frontmatter repaired")
            )
            guard let reloaded = self.ticket(withID: current.id), reloaded.fingerprint != current.fingerprint else { break }
            current = reloaded
        }
    }

    /// - Parameter oldValue: Value before the change. `nil` means the change cannot be undone
    ///   (e.g. an undo itself, or a severity that was missing before).
    private func perform(
        on ticket: Ticket, field: String?, oldValue: String?, value: String, moveTo destination: URL?,
        commitMessage: String, summary: String
    ) async {
        guard !pendingTicketIDs.contains(ticket.id) else { return }
        pendingTicketIDs.insert(ticket.id)
        // Until the scan after writing has finished, every status change in this file counts as our own.
        let fileName = ticket.fileURL.lastPathComponent
        ownWrites.insert(fileName)
        defer {
            pendingTicketIDs.remove(ticket.id)
            ownWrites.remove(fileName)
        }

        let clock = ContinuousClock()
        let started = clock.now
        do {
            let outcome = try await gated {
                try await TicketChange.apply(
                    field: field, value: value, to: ticket, moveTo: destination, commitMessage: commitMessage
                )
            }
            let written = clock.now
            // Without an old value there is nothing to undo. ⌘Z must not take back an earlier change instead.
            lastChange = oldValue.map {
                UndoableChange(
                    ticketID: ticket.ticketID,
                    fileName: ticket.fileURL.lastPathComponent,
                    field: field,
                    oldValue: $0,
                    newValue: value,
                    originalFolder: ticket.fileURL.deletingLastPathComponent()
                )
            }
            let undo = oldValue != nil
            // The push happens in the background, the card does not wait for it.
            if case .committed(let root) = outcome.git { pushQueue.schedule(root) }
            notice = switch outcome.git {
            case .committed:
                Notice(kind: .success, text: String(localized: "\(summary) · committed"), offersUndo: undo)
            case .commitFailed(let reason):
                Notice(kind: .error, text: String(localized: "\(summary) · file changed but not committed (\(reason)). Please commit it yourself."))
            case .notCommitted(let reason):
                Notice(kind: .success, text: "\(summary) · \(reason.text)", offersUndo: undo)
            }
            await reload()
            Self.log.notice("Changed: \(commitMessage, privacy: .public) · write and commit \(written - started, privacy: .public), reload \(clock.now - written, privacy: .public)")
            return
        } catch let error as TicketWriter.WriteError {
            if case .changedOnDisk = error {
                notice = Notice(kind: .warning, text: error.localizedDescription)
            } else {
                notice = Notice(kind: .error, text: error.localizedDescription)
            }
        } catch {
            notice = Notice(kind: .error, text: String(localized: "\(ticket.ticketID) not changed: \(error.localizedDescription)"))
        }
        await reload()
    }
}
