import AppKit
import SwiftUI

/// What can be done with a ticket, as menu items. Used by the right-click menu of a card and by "Ticket" in the menu bar,
/// so that nothing needs dragging or a right-click.
struct TicketActionsMenu: View {
    let ticket: Ticket
    let store: BoardStore

    /// Columns this ticket may move to, for changing the status without dragging.
    private var moveTargets: [BoardSchema.Column] {
        guard !ticket.isInTrash else { return [] }
        return store.schema.columns.filter { store.transition(for: ticket, to: $0) != nil }
    }

    var body: some View {
        if !moveTargets.isEmpty {
            Menu("Move to") {
                ForEach(moveTargets) { column in
                    Button(column.title) { Task { await store.move(ticket, to: column.id) } }
                }
            }
            .disabled(store.pendingTicketIDs.contains(ticket.id))
        }
        Menu("Severity") {
            ForEach(Severity.allCases, id: \.self) { severity in
                Toggle(severity.label, isOn: Binding(
                    get: { ticket.severity == severity },
                    set: { isOn in
                        if isOn { Task { await store.setSeverity(severity, for: ticket) } }
                    }
                ))
            }
        }
        .disabled(store.pendingTicketIDs.contains(ticket.id))
        Divider()
        Button("Open in Editor") { NSWorkspace.shared.open(ticket.fileURL) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ticket.fileURL]) }
        Divider()
        if store.schema.trashFolder != nil {
            if ticket.isInTrash {
                Button("Put Back") { Task { await store.restoreFromTrash(ticket) } }
            } else {
                Button("Move to Trash") { Task { await store.moveToTrash(ticket) } }
            }
            Divider()
        }
        Button("Copy Ticket ID") { Pasteboard.copy(ticket.ticketID) }
    }
}

/// The selected ticket of the active window, for "Ticket" in the menu bar.
struct TicketMenuTarget {
    let ticket: Ticket
    let store: BoardStore
}

#Preview("Normal") {
    Menu("Ticket") { TicketActionsMenu(ticket: PreviewData.normal, store: PreviewData.store) }
        .padding()
}

#Preview("Few fields") {
    Menu("Ticket") { TicketActionsMenu(ticket: PreviewData.minimal, store: PreviewData.store) }
        .padding()
}
