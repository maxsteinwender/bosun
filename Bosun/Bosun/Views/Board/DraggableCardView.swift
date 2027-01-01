import AppKit
import SwiftUI

/// A card in a column that can be grabbed and dragged.
/// While it is dragged, a dashed placeholder of the same height stays in its place.
struct DraggableCardView: View {
    let ticket: Ticket
    let store: BoardStore
    var isSelected = false
    var isPlaceholder = false
    @Binding var selection: Ticket.ID?
    var actions = CardDragActions()
    /// Reports the placeholder frame so the card springs back exactly there on cancel.
    var onPlaceholderFrame: (CGRect) -> Void = { _ in }

    /// Card frame in board space. Kept local so scrolling does not redraw the whole board.
    @State private var frame: CGRect = .zero
    @GestureState private var isDragging = false
    /// Where the "Copy ID" button is. Clicks on it do not open the detail.
    @State private var copyButtonFrame: CGRect = .zero

    var body: some View {
        TicketCardView(
            ticket: ticket,
            isSelected: isSelected,
            isPending: store.pendingTicketIDs.contains(ticket.id),
            isClaudeWorking: store.claudeActivity.isActive && store.claudeActivity.ticketID == ticket.ticketID,
            pendingBlockers: store.dependencies.pendingBlockers(of: ticket).map(\.ticketID),
            waiters: store.dependencies.waiters(of: ticket).map(\.ticketID),
            isDone: ticket.isInTrash || ticket.status == store.schema.doneStatus || ticket.isInDoneFolder,
            isNewFromRemote: store.newFromRemote.contains(ticket.fileURL.lastPathComponent),
            onCopyButtonFrame: { copyButtonFrame = $0 }
        )
        // Measure the button frame and click location in the same space.
        .coordinateSpace(.named(TicketCardView.coordinateSpace))
        .opacity(isPlaceholder ? 0 : 1)
        .overlay {
            if isPlaceholder {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BoardView.coordinateSpace)) } action: { newFrame in
            frame = newFrame
            if isPlaceholder { onPlaceholderFrame(newFrame) }
        }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(ticket.fileURL) }
        // Simultaneous instead of sequential: otherwise macOS waits after every click to see if a double-click follows,
        // and the detail appears noticeably late.
        // With location: if the click is on "Copy ID", only the button copies and the detail stays closed.
        .simultaneousGesture(SpatialTapGesture(coordinateSpace: .named(TicketCardView.coordinateSpace)).onEnded { tap in
            if TicketCardView.opensDetail(tapAt: tap.location, copyButtonFrame: copyButtonFrame) { selection = ticket.id }
        })
        .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(BoardView.coordinateSpace))
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { value in actions.changed(ticket, value.location, value.startLocation, frame) }
                .onEnded { _ in actions.ended() }
        )
        .onChange(of: isDragging) { wasDragging, dragging in
            // If the gesture ends without `onEnded` (cancelled), the board notices it here.
            if wasDragging, !dragging { actions.cancelled() }
        }
        .contextMenu { contextMenu }
        // With keyboard navigation turned on in macOS: Tab reaches the card, Space or Return opens it.
        .contentShape(.focusEffect, RoundedRectangle(cornerRadius: 12))
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.space, .return]) { _ in
            selection = ticket.id
            return .handled
        }
        // Gestures alone cannot be triggered by VoiceOver.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selection == ticket.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { selection = ticket.id }
    }

    @ViewBuilder
    private var contextMenu: some View {
        if store.canHandOffToClaude(ticket) {
            Button("Copy Start Prompt", systemImage: "doc.on.clipboard") { store.copyStartPrompt(ticket) }
            Button("Open in Claude Desktop", systemImage: "sparkles") { store.handOffToClaude(ticket) }
            Divider()
        }
        TicketActionsMenu(ticket: ticket, store: store)
    }
}

#Preview("Normal and placeholder") {
    VStack {
        DraggableCardView(ticket: PreviewData.normal, store: PreviewData.store, selection: .constant(nil))
        DraggableCardView(ticket: PreviewData.longTitle, store: PreviewData.store, isPlaceholder: true, selection: .constant(nil))
    }
    .frame(width: 264)
    .padding()
}
