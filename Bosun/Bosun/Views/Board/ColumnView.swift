import SwiftUI
import UniformTypeIdentifiers

/// A column of the board with header (title, count) and a vertically scrolling card list.
/// While a card is dragged, the column shows whether it accepts it and, if allowed, opens
/// a gap where the card would land.
struct ColumnView: View {
    let store: BoardStore
    let column: BoardSchema.Column
    @Binding var selection: Ticket.ID?
    /// The card being dragged, if any.
    var drag: BoardDrag?
    /// Allowed or forbidden while the dragged card is over this column. Otherwise `nil`.
    var dropState: DropState?
    var actions = CardDragActions()
    /// Reports frames to the board: the column itself, the gap and the placeholder of the dragged card.
    var onFrame: (CGRect) -> Void = { _ in }
    var onGapFrame: (CGRect) -> Void = { _ in }
    var onPlaceholderFrame: (CGRect) -> Void = { _ in }
    /// Collapsed: only a narrow strip with icon, count and title. Dropping still works.
    var isCollapsed = false
    var onToggleCollapsed: () -> Void = {}
    /// Search and filter of the board.
    var filter = TicketFilter.empty
    /// "+" in the header: new ticket in this column. `nil` hides the button.
    var onAddTicket: (() -> Void)?
    /// Another column was dragged onto this one and should take its place. `nil`: reordering off.
    var onDropColumn: (@MainActor (String) -> Void)?

    /// Rename column: the entered name. `nil` hides the entry.
    var onRename: ((String) -> Void)?
    /// Discard the custom name, only if the column is renamed.
    var onResetTitle: (() -> Void)?
    /// Hide column.
    var onHide: (() -> Void)?

    @State private var isColumnDropTarget = false
    /// The name is being edited in the column header. Set from outside only for previews.
    @State var isRenaming = false
    @State var draftTitle = ""
    @FocusState private var titleFieldFocused: Bool

    @Environment(\.columnStyle) private var columnStyle
    @AppStorage(DoneWindow.storageKey) private var doneWindow: DoneWindow = .week

    static let width: CGFloat = 280
    static let collapsedWidth: CGFloat = 44

    enum DropState {
        case allowed, forbidden
    }

    /// One row of the list: a card or the gap for the dragged card.
    private enum Row: Identifiable {
        case ticket(Ticket)
        case gap

        var id: String {
            switch self {
            case .ticket(let ticket): ticket.id.path(percentEncoded: false)
            case .gap: "__gap"
            }
        }
    }

    private var isDoneColumn: Bool { column.id == store.schema.doneStatus }
    /// All tickets of the column, in Done without the time filter.
    private var allTickets: [Ticket] { store.tickets(in: column) }
    /// In Done only the selected time range, otherwise all.
    private var windowTickets: [Ticket] { isDoneColumn ? store.doneTickets(in: doneWindow) : allTickets }
    /// What the column shows: time range, then search and filter.
    private var tickets: [Ticket] {
        filter.isActive ? windowTickets.filter { filter.matches($0, dependencies: store.dependencies) } : windowTickets
    }
    /// Done tickets hidden by the time range.
    private var hiddenCount: Int { allTickets.count - windowTickets.count }
    /// Counter in the header: with an active filter "3 of 12".
    private var countText: String {
        filter.isActive ? String(localized: "\(tickets.count) of \(windowTickets.count)") : "\(tickets.count)"
    }

    /// Tickets without the already moved version of the dragged card. While Bosun writes,
    /// the floating card sits in the gap, and the new file should not appear twice.
    private var listedTickets: [Ticket] {
        guard let drag, drag.phase == .committing else { return tickets }
        return tickets.filter { $0.id == drag.ticket.id || $0.fileURL.lastPathComponent != drag.ticket.fileURL.lastPathComponent }
    }

    private var gapIndex: Int? {
        guard dropState == .allowed, let drag, !isCollapsed else { return nil }
        return store.insertionIndex(for: drag.ticket, into: column, among: listedTickets)
    }

    private var rows: [Row] {
        var rows = listedTickets.map(Row.ticket)
        if let gapIndex { rows.insert(.gap, at: min(gapIndex, rows.count)) }
        return rows
    }

    var body: some View {
        Group {
            if isCollapsed { collapsedContent } else { expandedContent }
        }
        .background { columnBackground }
        // Right-click anywhere in the column, including the empty area below the cards.
        // Cards have their own menu, which takes precedence inside.
        .contentShape(Rectangle())
        .contextMenu { columnMenu }
        .overlay {
            if let dropState {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(dropState == .allowed ? Color.brand : .red, lineWidth: 1.5)
            }
        }
        .overlay(alignment: .bottom) {
            if dropState == .forbidden, let drag, !isCollapsed {
                Text("\(store.schema.column(forStatus: drag.ticket.status).title) → \(column.title) is not allowed in this backlog")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.red, in: Capsule())
                    .padding(10)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BoardView.coordinateSpace)) } action: { onFrame($0) }
        // Reorder columns: drag a column header onto another one and it takes that place.
        // Report as "move", not "copy": otherwise the mouse pointer shows a plus.
        .onDrop(of: [.plainText], delegate: ColumnDropDelegate(
            columnID: column.id,
            isTargeted: $isColumnDropTarget,
            onDrop: onDropColumn
        ))
        .overlay {
            if isColumnDropTarget {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.brand, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
        .animation(.easeOut(duration: 0.15), value: dropState)
        .animation(.spring(duration: 0.3, bounce: 0.15), value: isCollapsed)
    }

    /// Narrow strip: click expands.
    private var collapsedContent: some View {
        VStack(spacing: 10) {
            dot
                .padding(.top, 4)
            Text(filter.isActive ? tickets.count : allTickets.count, format: .number)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Text(column.title)
                .font(.headline)
                .fixedSize()
                .rotationEffect(.degrees(90))
                .frame(width: 20, height: 120)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .frame(width: Self.collapsedWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleCollapsed)
        .draggable(column.id) { dragPreview }
        .help("Expand \(column.title), or drag to reorder")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onToggleCollapsed)
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if rows.isEmpty {
                VStack(spacing: 8) {
                    Text(emptyText)
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                    if hiddenCount > 0 { showAllButton }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 24)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows) { row in
                            switch row {
                            case .ticket(let ticket): card(for: ticket)
                            case .gap: gap
                            }
                        }
                        if hiddenCount > 0 {
                            showAllButton.padding(.top, 4)
                        }
                    }
                    // Room for the shadow on hover, otherwise the scroll area clips it.
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                    .padding(.bottom, 8)
                    .animation(.spring(duration: 0.3, bounce: 0.2), value: gapIndex)
                }
                .scrollIndicators(.never)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                dot
                if isRenaming {
                    TextField("Name", text: $draftTitle)
                        .textFieldStyle(.roundedBorder)
                        .font(.headline)
                        .focused($titleFieldFocused)
                        // Focus the field right away, otherwise Return and Esc do not work and you are stuck.
                        .onAppear { titleFieldFocused = true }
                        .onSubmit { finishRenaming(save: true) }
                        .onExitCommand { finishRenaming(save: false) }
                    // A visible way out, even without a keyboard.
                    Button("Apply", systemImage: "checkmark") { finishRenaming(save: true) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.brand)
                        .help("Apply name (Return)")
                    Button("Cancel", systemImage: "xmark") { finishRenaming(save: false) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Cancel (Esc)")
                } else {
                    Text(column.title)
                        .font(.headline)
                        // Double-clicking the name renames it.
                        .onTapGesture(count: 2) { if onRename != nil { startRenaming() } }
                }
            }
            .help(isRenaming || onRename == nil ? column.title : String(localized: "\(column.title) · Double-click to rename"))
            Spacer()
            if !isRenaming, let onAddTicket {
                Button("New Ticket", systemImage: "plus", action: onAddTicket)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("New ticket in “\(column.title)”")
            }
            // While renaming, the field gets the space.
            if !isRenaming {
                if column.collapsed || column.id == BoardSchema.trashColumn.id {
                    Button("Collapse", systemImage: "chevron.right.2", action: onToggleCollapsed)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Collapse \(column.title)")
                }
                if isDoneColumn {
                    doneWindowMenu
                } else {
                    Text(countText)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .draggable(column.id) { dragPreview }
    }

    /// Column context menu on right-click.
    @ViewBuilder
    private var columnMenu: some View {
        if let onAddTicket {
            Button("New ticket in “\(column.title)”", systemImage: "plus", action: onAddTicket)
            Divider()
        }
        Button(isCollapsed ? "Expand" : "Collapse",
               systemImage: isCollapsed ? "chevron.left.2" : "chevron.right.2",
               action: onToggleCollapsed)
        if onRename != nil || onHide != nil {
            Divider()
        }
        if onRename != nil {
            Button("Rename…", systemImage: "pencil") { startRenaming() }
        }
        if let onResetTitle {
            Button("Use Original Name", systemImage: "arrow.uturn.backward", action: onResetTitle)
        }
        if let onHide {
            Button("Hide", systemImage: "eye.slash", action: onHide)
        }
        if isDoneColumn {
            Picker("Period", selection: $doneWindow) {
                ForEach(DoneWindow.allCases) { window in
                    Text(window.label).tag(window)
                }
            }
        }
    }

    private func startRenaming() {
        if isCollapsed { onToggleCollapsed() }
        draftTitle = column.title
        isRenaming = true
    }

    /// Return or ✓ saves, Esc or ✕ discards.
    private func finishRenaming(save: Bool) {
        guard isRenaming else { return }
        isRenaming = false
        if save { onRename?(draftTitle) }
    }

    /// What follows the mouse while reordering: dot and title of the column.
    private var dragPreview: some View {
        HStack(spacing: 8) {
            dot
            Text(column.title).font(.headline)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }

    private var emptyText: String {
        if filter.isActive && !windowTickets.isEmpty { return String(localized: "No matches") }
        return hiddenCount > 0 ? String(localized: "Nothing done in the last \(doneWindow.shortLabel)") : String(localized: "No tickets")
    }

    /// Time range of the Done column, with counter "12 of 104".
    private var doneWindowMenu: some View {
        Menu {
            Picker("Period", selection: $doneWindow) {
                ForEach(DoneWindow.allCases) { window in
                    Text(window.label).tag(window)
                }
            }
            .pickerStyle(.inline)
        } label: {
            // A single text: macOS shows only the first text of a stack in menu buttons.
            Text("\(doneWindow.shortLabel) · \(doneCountText)")
                .font(.callout.monospacedDigit())
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .fixedSize()
        .help("Which finished tickets are shown")
    }

    /// Done: "12 of 104" for the time range, with a filter "3 of 12".
    private var doneCountText: String {
        if filter.isActive { return String(localized: "\(tickets.count) of \(windowTickets.count)") }
        return hiddenCount > 0 ? String(localized: "\(windowTickets.count) of \(allTickets.count)") : "\(allTickets.count)"
    }

    private var showAllButton: some View {
        Button("Show all \(allTickets.count)") { doneWindow = .all }
            .buttonStyle(.link)
            .font(.callout)
    }

    /// The gap where the dragged card would land.
    private var gap: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(Color.brand.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .background(Color.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .frame(height: drag?.cardSize.height ?? 80)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BoardView.coordinateSpace)) } action: { onGapFrame($0) }
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private var isColored: Bool { columnStyle == .color }

    /// Color dot in the header: the column color, grey in Mono.
    private var dot: some View {
        Circle()
            .fill(isColored ? column.tint : Color.secondary)
            .frame(width: 8, height: 8)
    }

    /// Neutral background, color only in the dot. On an allowed drop a hint of accent color.
    private var columnBackground: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(dropState == .allowed ? Color.brand.opacity(0.07) : Color.primary.opacity(0.04))
    }

    private func card(for ticket: Ticket) -> some View {
        DraggableCardView(
            ticket: ticket,
            store: store,
            isSelected: selection == ticket.id,
            isPlaceholder: drag?.ticket.id == ticket.id,
            selection: $selection,
            actions: actions,
            onPlaceholderFrame: onPlaceholderFrame
        )
    }
}

/// Accepts a dragged column (its ID as text) and reports the action as a move.
private struct ColumnDropDelegate: DropDelegate {
    let columnID: String
    @Binding var isTargeted: Bool
    let onDrop: (@MainActor (String) -> Void)?

    func validateDrop(info: DropInfo) -> Bool {
        onDrop != nil && info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) { isTargeted = true }
    func dropExited(info: DropInfo) { isTargeted = false }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard let onDrop, let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let target = columnID
        _ = provider.loadTransferable(type: String.self) { result in
            guard case .success(let moved) = result, moved != target else { return }
            Task { @MainActor in onDrop(moved) }
        }
        return true
    }
}

#Preview("With tickets") {
    @Previewable @State var selection: Ticket.ID? = PreviewData.longTitle.id
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "open"), selection: $selection, onAddTicket: {})
        .frame(height: 500)
        .padding()
}

#Preview("With search: 1 of 3") {
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "open"), selection: .constant(nil),
               filter: TicketFilter(text: "laptop"))
        .frame(height: 400)
}

#Preview("No matches") {
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "open"), selection: .constant(nil),
               filter: TicketFilter(text: "does not exist"))
        .frame(height: 300)
}

#Preview("Empty") {
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "in-progress"), selection: .constant(nil))
        .frame(height: 300)
        .padding()
}

#Preview("Drop allowed, with gap") {
    ColumnView(
        store: PreviewData.store,
        column: BoardSchema.standard.column(forStatus: "done"),
        selection: .constant(nil),
        drag: PreviewData.drag(phase: .dragging),
        dropState: .allowed
    )
    .frame(height: 460)
    .padding()
    .defaultAppStorage(PreviewData.weekDefaults)
}

#Preview("Drop rejected") {
    ColumnView(
        store: PreviewData.store,
        column: BoardSchema.standard.column(forStatus: "in-progress"),
        selection: .constant(nil),
        drag: PreviewData.drag(phase: .dragging),
        dropState: .forbidden
    )
    .frame(height: 400)
    .padding()
}

#Preview("Source with placeholder") {
    ColumnView(
        store: PreviewData.store,
        column: BoardSchema.standard.column(forStatus: "review"),
        selection: .constant(nil),
        drag: PreviewData.drag(phase: .dragging)
    )
    .frame(height: 400)
    .padding()
}

#Preview("All columns in color") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(BoardSchema.standard.columns) { column in
            ColumnView(store: PreviewData.store, column: column, selection: .constant(nil))
        }
    }
    .padding()
    .frame(height: 420)
    .environment(\.columnStyle, .color)
}

#Preview("Done, last 7 days") {
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "done"), selection: .constant(nil))
        .frame(height: 420)
        .padding()
        .defaultAppStorage(PreviewData.weekDefaults)
}

#Preview("Collapsed: parked and trash") {
    HStack(alignment: .top, spacing: 12) {
        ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "open"), selection: .constant(nil))
        ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "parked"), selection: .constant(nil), isCollapsed: true)
        ColumnView(store: PreviewData.store, column: BoardSchema.trashColumn, selection: .constant(nil), isCollapsed: true)
    }
    .padding()
    .frame(height: 420)
}

#Preview("Trash expanded") {
    ColumnView(store: PreviewData.store, column: BoardSchema.trashColumn, selection: .constant(nil))
        .frame(height: 360)
        .padding()
}

#Preview("Renaming") {
    ColumnView(store: PreviewData.store, column: BoardSchema.standard.column(forStatus: "review"), selection: .constant(nil),
               onAddTicket: {}, onRename: { _ in }, onHide: {}, isRenaming: true, draftTitle: "To check")
        .frame(height: 300)
        .padding()
}
