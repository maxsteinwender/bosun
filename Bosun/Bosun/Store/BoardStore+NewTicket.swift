import Foundation
import OSLog

/// Creating a new ticket.
extension BoardStore {
    private var allTickets: [Ticket] { Array(ticketsByColumn.values.joined()) }

    /// Prefixes in the repo, most frequent first.
    var knownPrefixes: [String] {
        let counts = Dictionary(grouping: allTickets) { TicketFilter.prefix(of: $0.ticketID) }.mapValues(\.count)
        return counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
    }

    /// Language of the severity values in the repo: from the tickets, else from the template, else the app's.
    var severityWording: Severity.Wording {
        Severity.Wording.prevailing(in: allTickets.lazy.compactMap(\.severityValue))
            ?? ticketTemplate.fieldValues["severity"].flatMap(Severity.Wording.init)
            ?? .app
    }

    /// Targets in the repo, alphabetically.
    var knownTargets: [String] {
        Set(allTickets.compactMap(\.target)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Values of a field Bosun does not know (e.g. `owner`), from all tickets, alphabetically.
    func knownValues(forField field: String) -> [String] {
        Set(allTickets.compactMap { $0.otherFields[field] }).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The repo assigns IDs without a prefix, just numbers like `001`: all tickets look like that.
    /// Without tickets the folder decides: `docs/tickets/` uses the number-only format.
    var usesUnprefixedIDs: Bool {
        let tickets = allTickets
        if tickets.isEmpty {
            guard let backlogURL else { return false }
            let url = backlogURL.standardizedFileURL
            return url.lastPathComponent == "tickets" && url.deletingLastPathComponent().lastPathComponent == "docs"
        }
        return tickets.allSatisfy { NewTicketDraft.isUnprefixedID($0.ticketID) }
    }

    /// Defaults for the dialog: prefix of the most recently changed ticket, status from the column.
    func newTicketDraft(status: String?, now: Date = .now) -> NewTicketDraft {
        let latest = allTickets.max { $0.fingerprint.modificationDate < $1.fingerprint.modificationDate }
        let unprefixed = usesUnprefixedIDs
        // Fields Bosun does not know: value from the template, else from the most recently changed ticket.
        let template = ticketTemplate
        let otherFields = Dictionary(uniqueKeysWithValues: template.otherFieldNames.map { field in
            (field, template.fieldValues[field] ?? latest?.otherFields[field] ?? "")
        })
        let prefix = latest.map { TicketFilter.prefix(of: $0.ticketID) } ?? knownPrefixes.first ?? ""
        return NewTicketDraft(
            prefix: unprefixed ? "" : prefix,
            status: status ?? schema.columns.first { $0.id == "open" }?.id ?? schema.columns.first?.id ?? "open",
            severityWording: severityWording,
            target: latest?.target ?? "",
            source: "\(MacUser.firstName), \(AppLanguage.current.fileDate(now)), Bosun",
            unprefixed: unprefixed,
            otherFields: otherFields
        )
    }

    /// Columns a new ticket may be created in: all except Done.
    var newTicketColumns: [BoardSchema.Column] {
        schema.columns.filter { $0.id != schema.doneStatus }
    }

    /// The ID the ticket will probably get (`TicketCreator` assigns the final one when writing).
    func expectedID(for prefix: String) -> String {
        NewTicketDraft.nextID(
            prefix: prefix,
            existing: allTickets.map(\.ticketID) + NewTicketDraft.ids(fromFileNames: issues.map(\.fileURL.lastPathComponent))
                + remoteReservedIDs
        )
    }

    /// Creates the ticket, reloads and selects the new card. Returns `true` on success.
    @discardableResult
    func createTicket(_ draft: NewTicketDraft) async -> Bool {
        guard let backlogURL, draft.problems.isEmpty else { return false }
        // Pull from the remote first, so the number is not already taken there.
        await syncWithRemote(.beforeNewTicket)
        // Also the IDs inside the files: not every file name contains its ID.
        let reserved = remoteReservedIDs + allTickets.map(\.ticketID)
        let schema = schema
        let expectedName = draft.fileName(id: expectedID(for: draft.prefix))
        // The new ticket is not an outside change, so no banner for it.
        ownWrites.insert(expectedName)
        defer { ownWrites.remove(expectedName) }

        do {
            let outcome = try await gated {
                try await TicketCreator.createInBackground(draft, in: backlogURL, schema: schema, reservedIDs: reserved)
            }
            ownWrites.insert(outcome.fileURL.lastPathComponent)
            defer { ownWrites.remove(outcome.fileURL.lastPathComponent) }
            if case .committed(let root) = outcome.git { pushQueue.schedule(root) }
            notice = switch outcome.git {
            case .committed:
                Notice(kind: .success, text: String(localized: "\(outcome.id) created · committed"))
            case .commitFailed(let reason):
                Notice(kind: .error, text: String(localized: "\(outcome.id) created but not committed (\(reason)). Please commit it yourself."))
            case .notCommitted(let reason): Notice(kind: .success, text: String(localized: "\(outcome.id) created · \(reason.text)"))
            }
            Self.log.notice("Created: \(outcome.fileURL.lastPathComponent, privacy: .public)")
            await reload()
            requestedSelection = outcome.fileURL.lastPathComponent
            return true
        } catch {
            notice = Notice(kind: .error, text: String(localized: "Ticket not created: \(error.localizedDescription)"))
            await reload()
            return false
        }
    }
}
