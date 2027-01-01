import SwiftUI

/// The board: all columns side by side, details of the selected ticket on the right.
/// Cards can be dragged within the board: they float above everything, columns open a gap,
/// and on release the card springs to its target or back.
struct BoardView: View {
    /// Shared coordinate space for all positions while dragging.
    nonisolated static let coordinateSpace = "board"

    let store: BoardStore
    @State private var selection: Ticket.ID?
    /// Search and filter. They stay until the project changes.
    @State private var filter = TicketFilter.empty
    /// For the help button in the header.
    @Environment(\.headerContext) private var headerContext
    /// ⌘F counts up, then the search field in the header takes focus.
    @State private var searchFocusRequest = 0
    /// Open "New Ticket" dialog, with the column it came from.
    @State private var newTicket: NewTicketRequest?
    /// Width of the visible area, so that the free space right of the columns is clickable too.
    @State private var viewportWidth: CGFloat = 0

    /// Columns that differ from the default (schema `collapsed`): comma-separated status values.
    @AppStorage("toggledColumns") private var toggledColumns = ""
    /// Pull new tickets from the remote automatically. Here only for the notice text.
    @AppStorage(BoardStore.autoPullKey) private var autoPull = true
    /// Custom column order per project (JSON), see `ColumnOrder`.
    @AppStorage(ColumnOrder.storageKey) private var columnOrdersJSON = "{}"

    // Dragging
    @State private var drag: BoardDrag?
    @State private var columnFrames: [String: CGRect] = [:]
    @State private var gapFrame: CGRect?
    @State private var viewportFrame: CGRect = .zero
    @State private var scrollPosition = ScrollPosition(edge: .leading)
    @State private var scrollGeometry: ScrollGeometry?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(orderedColumns) { column in
                        ColumnView(
                            store: store,
                            column: column,
                            selection: $selection,
                            drag: drag,
                            dropState: dropState(for: column),
                            actions: dragActions,
                            onFrame: { columnFrames[column.id] = $0 },
                            onGapFrame: { gapFrame = $0 },
                            onPlaceholderFrame: { frame in
                                if drag?.phase == .dragging { drag?.originFrame = frame }
                            },
                            isCollapsed: isCollapsed(column),
                            onToggleCollapsed: { toggleCollapsed(column) },
                            filter: filter,
                            onAddTicket: store.newTicketColumns.contains(column) ? { openNewTicket(status: column.id) } : nil,
                            onDropColumn: { moved in moveColumn(moved, onto: column.id) },
                            onRename: { title in store.columnCustomization.rename(column.id, to: title, original: originalTitle(of: column)) },
                            onResetTitle: store.columnCustomization.titles[column.id] == nil ? nil : {
                                store.columnCustomization.rename(column.id, to: "", original: originalTitle(of: column))
                            },
                            onHide: { withAnimation(.spring(duration: 0.3, bounce: 0.15)) { store.columnCustomization.setHidden(column.id, true) } }
                        )
                    }
                }
                .padding()
                .frame(minWidth: viewportWidth, maxHeight: .infinity, alignment: .topLeading)
                // A click on an empty spot of the board closes the side panel. Cards have their own clicks and take
                // precedence.
                .contentShape(Rectangle())
                .onTapGesture { selection = nil }
            }
            // No visible scroll bar; scroll with the trackpad, Shift+mouse wheel or by dragging to the edge.
            .scrollIndicators(.never)
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { _, geometry in scrollGeometry = geometry }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.coordinateSpace)) } action: { frame in
                viewportFrame = frame
                viewportWidth = frame.width
            }

            if let drag {
                FloatingCardView(drag: drag)
                    .offset(x: drag.cardOrigin.x, y: drag.cardOrigin.y)
            }
        }
        .coordinateSpace(.named(Self.coordinateSpace))
        .focusedSceneValue(\.findInBoard, FindAction { searchFocusRequest += 1 })
        .focusedSceneValue(\.newTicket, NewTicketAction { openNewTicket(status: nil) })
        .focusedSceneValue(\.ticketMenu, store.ticket(withID: selection).map { TicketMenuTarget(ticket: $0, store: store) })
        .focusedSceneValue(\.copyStartPrompt, copyPromptAction)
        .focusedSceneValue(\.handOffToClaude, handOffAction)
        .onChange(of: store.requestedSelection, initial: true) { _, fileName in
            // A notice, notification or the menu bar wants to show a specific card.
            guard let fileName else { return }
            let all = store.ticketsByColumn.values.joined()
            if let ticket = all.first(where: { $0.fileURL.lastPathComponent == fileName }) {
                selection = ticket.id
            }
            store.requestedSelection = nil
        }
        .task(id: autoscrollDirection) { await autoscroll(autoscrollDirection) }
        // Opened means seen: "New" disappears.
        .onChange(of: selection) { _, id in
            if let ticket = store.ticket(withID: id) { store.markSeen(ticket.fileURL.lastPathComponent) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            banners
        }
        .windowToolbar(showsHelpButton: false) { toolbarItems }
        .overlay(alignment: .bottom) {
            if let notice = store.notice {
                NoticeBanner(notice: notice, onUndo: store.lastChange == nil ? nil : { Task { await store.undoLastChange() } }) {
                    store.dismissNotice(notice.id)
                }
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: notice.id) {
                        try? await Task.sleep(for: .seconds(notice.offersUndo ? 8 : notice.kind == .success ? 4 : 10))
                        store.dismissNotice(notice.id)
                    }
            }
        }
        .animation(.spring(duration: 0.3), value: store.notice)
        .focusedSceneValue(\.undoLastChange, store.lastChange == nil ? nil : UndoAction { Task { await store.undoLastChange() } })
        // The detail floats as a glass card on the right above the board and slides in with a spring.
        .overlay(alignment: .topTrailing) {
            if let request = newTicket {
                // New ticket in the same card as the detail, instead of a window on top.
                DetailCard {
                    NewTicketSheet(store: store, draft: store.newTicketDraft(status: request.status)) { newTicket = nil }
                        .id(request.id)
                }
                .padding(10)
                .transition(.offset(x: 120).combined(with: .opacity))
            } else if selection != nil {
                DetailCard {
                    detail
                        // Another ticket selected: briefly cross-fade the content instead of sliding the card in again.
                        .id(selection)
                        .transition(.opacity)
                        .animation(.easeOut(duration: 0.12), value: selection)
                }
                .padding(10)
                // Clearly from the right, fast and with a slight overshoot.
                .transition(.offset(x: 120).combined(with: .opacity))
                // A commit does not change the folder, so reload the history when a ticket is opened.
                .task(id: selection) { await store.refreshHistory() }
            }
        }
        .animation(.spring(duration: 0.28, bounce: 0.22), value: selection == nil && newTicket == nil)
    }

    /// Which "New Ticket" dialog is open. Every opening is new, even from the same column.
    struct NewTicketRequest: Identifiable {
        let id = UUID()
        let status: String?
    }

    // MARK: Column order

    private var orderKey: String { store.backlogURL?.path(percentEncoded: false) ?? "" }

    /// Columns in the order the user dragged them for this project, without hidden ones.
    private var orderedColumns: [BoardSchema.Column] {
        store.columnCustomization.visible(ColumnOrder.apply(ColumnOrder.decode(columnOrdersJSON)[orderKey] ?? [], to: store.visibleColumns))
    }

    /// Hidden columns that contain tickets, with their count.
    private var hiddenTicketCount: Int {
        store.visibleColumns
            .filter { store.columnCustomization.hidden.contains($0.id) }
            .reduce(0) { $0 + store.tickets(in: $1).count }
    }

    /// Original name of a column from the repo, without renaming.
    private func originalTitle(of column: BoardSchema.Column) -> String {
        store.baseSchema.columns.first { $0.id == column.id }?.title ?? column.title
    }

    private func moveColumn(_ moved: String, onto target: String) {
        var orders = ColumnOrder.decode(columnOrdersJSON)
        withAnimation(.spring(duration: 0.3, bounce: 0.15)) {
            orders[orderKey] = ColumnOrder.move(moved, onto: target, in: orderedColumns.map(\.id))
            columnOrdersJSON = ColumnOrder.encode(orders)
        }
    }

    /// Right side of the header: search, then reload and filter in one capsule, "+" on its own.
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        // Pushes everything after it to the right edge.
        ToolbarSpacer(.flexible, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            HeaderSearchField(text: $filter.text, prompt: String(localized: "ID, title, severity, target"), focusRequest: searchFocusRequest)
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Reload", systemImage: "arrow.clockwise") { Task { await store.reload() } }
                .keyboardShortcut(.reload)
                .help("Reload (\(BosunShortcut.reload.label))")
            FilterMenu(filter: $filter, prefixes: filterPrefixes, targets: filterTargets)
            // Between filter and plus.
            if let projects = headerContext?.projects {
                HelpButton(projects: projects)
            }
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            Button("New Ticket", systemImage: "plus") { openNewTicket(status: nil) }
                .buttonStyle(.glassProminent)
                // Strong brand blue for areas with white text; `.brand` is lighter in dark mode and looked disabled.
                .tint(.accentFill)
                .help("Create a new ticket (\(BosunShortcut.newTicket.label))")
        }
    }

    /// ⇧⌘C copies the start prompt of the selected ticket.
    private var copyPromptAction: HandOffAction? {
        guard let ticket = store.ticket(withID: selection), store.canHandOffToClaude(ticket) else { return nil }
        return HandOffAction { store.copyStartPrompt(ticket) }
    }

    /// ⇧⌘↩ opens the selected ticket in Claude Desktop.
    private var handOffAction: HandOffAction? {
        guard let ticket = store.ticket(withID: selection), store.canHandOffToClaude(ticket) else { return nil }
        return HandOffAction { store.handOffToClaude(ticket) }
    }

    private func openNewTicket(status: String?) {
        selection = nil
        newTicket = NewTicketRequest(status: status)
    }

    // MARK: Filter

    private var allTickets: [Ticket] { Array(store.ticketsByColumn.values.joined()) }

    private var filterPrefixes: [String] {
        Set(allTickets.map { TicketFilter.prefix(of: $0.ticketID) }).sorted()
    }

    private var filterTargets: [String] {
        Set(allTickets.compactMap(\.target)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: Dragging

    private var dragActions: CardDragActions {
        CardDragActions(
            changed: { ticket, location, start, frame in dragChanged(ticket, location: location, start: start, cardFrame: frame) },
            ended: { dragEnded() },
            cancelled: {
                // `onEnded` arrives before this message. If the card is still "dragging" after it, the gesture was
                // cancelled.
                Task { if drag?.phase == .dragging { returnCard() } }
            }
        )
    }

    private func dragChanged(_ ticket: Ticket, location: CGPoint, start: CGPoint, cardFrame: CGRect) {
        if drag == nil {
            // Nothing is dragged out of the trash; put tickets back via right-click.
            guard !store.pendingTicketIDs.contains(ticket.id), !ticket.isInTrash else { return }
            drag = BoardDrag(
                ticket: ticket,
                cardSize: cardFrame.size,
                grabOffset: CGSize(width: start.x - cardFrame.minX, height: start.y - cardFrame.minY),
                originFrame: cardFrame,
                location: location
            )
        }
        guard drag?.phase == .dragging, drag?.ticket.id == ticket.id else { return }
        drag?.location = location
        updateTarget()
    }

    private func updateTarget() {
        guard let drag, drag.phase == .dragging else { return }
        self.drag?.targetColumnID = BoardDrag.column(at: drag.location.x, in: columnFrames)
    }

    private func dragEnded() {
        guard let current = drag, current.phase == .dragging else { return }
        // Trash: the card shrinks into the column and the file moves to the trash folder.
        if current.targetColumnID == BoardSchema.trashColumn.id, let frame = columnFrames[BoardSchema.trashColumn.id] {
            settle(current, into: frame) { await store.moveToTrash(current.ticket) }
            return
        }
        if let target = current.targetColumnID,
           target != current.ticket.status,
           let column = store.visibleColumns.first(where: { $0.id == target }),
           let transition = store.transition(for: current.ticket, to: column),
           let gap = isCollapsed(column) ? columnFrames[target] : gapFrame {
            // No dialog: the card springs into the gap and is written right away.
            withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
                drag?.location = current.location(placingCardAt: gap)
                drag?.phase = .committing
            }
            Task {
                await store.move(current.ticket, to: transition.to)
                // Only now is the real card in the target column, so the floating one can go.
                drag = nil
                gapFrame = nil
            }
        } else {
            returnCard()
        }
    }

    /// The card springs into `frame` and stays there until `write` is done.
    private func settle(_ current: BoardDrag, into frame: CGRect, write: @escaping () async -> Void) {
        withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
            drag?.location = current.location(placingCardAt: frame)
            drag?.phase = .committing
        }
        Task {
            await write()
            drag = nil
            gapFrame = nil
        }
    }

    private func isCollapsed(_ column: BoardSchema.Column) -> Bool {
        let toggled = Set(toggledColumns.split(separator: ",").map(String.init))
        return column.collapsed != toggled.contains(column.id)
    }

    private func toggleCollapsed(_ column: BoardSchema.Column) {
        var toggled = Set(toggledColumns.split(separator: ",").map(String.init))
        if toggled.contains(column.id) { toggled.remove(column.id) } else { toggled.insert(column.id) }
        toggledColumns = toggled.sorted().joined(separator: ",")
    }

    /// The card springs back to its old place, then dragging is over.
    private func returnCard() {
        guard let current = drag, current.phase != .returning, current.phase != .committing else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
            drag?.location = current.location(placingCardAt: current.originFrame)
            drag?.phase = .returning
        } completion: {
            if drag?.phase == .returning {
                drag = nil
                gapFrame = nil
            }
        }
    }

    private func dropState(for column: BoardSchema.Column) -> ColumnView.DropState? {
        guard let drag, drag.targetColumnID == column.id, drag.phase != .returning else { return nil }
        if column.id == BoardSchema.trashColumn.id { return .allowed }
        guard drag.ticket.status != column.id else { return nil }
        if store.transition(for: drag.ticket, to: column) != nil { return .allowed }
        return drag.phase == .dragging ? .forbidden : nil
    }

    private var autoscrollDirection: Int {
        guard let drag, drag.phase == .dragging else { return 0 }
        return BoardDrag.autoscrollDirection(at: drag.location.x, viewport: viewportFrame)
    }

    /// Scrolls the board while the card is held at the edge.
    private func autoscroll(_ direction: Int) async {
        guard direction != 0 else { return }
        while !Task.isCancelled {
            if let geometry = scrollGeometry {
                let maxX = max(0, geometry.contentSize.width - geometry.containerSize.width)
                let next = min(max(0, geometry.contentOffset.x + CGFloat(direction) * 14), maxX)
                if next != geometry.contentOffset.x { scrollPosition.scrollTo(x: next) }
            }
            updateTarget()
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    @ViewBuilder
    private var banners: some View {
        // Sync with the remote: notice with a button, or what is in the way.
        if let content = RemoteBanner.Content(state: store.remoteState, place: store.remotePlace, autoPull: autoPull) {
            RemoteBanner(content: content, isUpdating: store.isUpdatingFromRemote) {
                Task { await store.updateFromRemote() }
            }
            .padding([.horizontal, .top])
        }
        if let error = store.folderError {
            Label(error, systemImage: "xmark.octagon.fill")
                .symbolRenderingMode(.multicolor)
                .font(.callout)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .padding([.horizontal, .top])
        } else if !store.issues.isEmpty {
            LoadIssuesBanner(issues: store.issues)
                .padding([.horizontal, .top])
        }
        if !store.duplicateIDs.isEmpty {
            DuplicateIDsBanner(duplicates: store.duplicateIDs)
                .padding([.horizontal, .top])
        }
        if !store.columnCustomization.hidden.isEmpty {
            HiddenColumnsBanner(ticketCount: hiddenTicketCount, columnCount: store.columnCustomization.hidden.count) {
                withAnimation(.spring(duration: 0.3, bounce: 0.15)) { store.columnCustomization.hidden = [] }
            }
            .padding([.horizontal, .top])
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let ticket = store.ticket(withID: selection) {
            TicketDetailView(
                ticket: ticket,
                schema: store.schema,
                isPending: store.pendingTicketIDs.contains(ticket.id),
                history: store.history.filter { $0.fileName == ticket.fileURL.lastPathComponent },
                onSetSeverity: { severity in Task { await store.setSeverity(severity, for: ticket) } },
                onClose: { selection = nil },
                blockers: store.dependencies.blockers(of: ticket),
                waiters: store.dependencies.waiters(of: ticket),
                onRepair: ticket.repair == nil ? nil : { Task { await store.repairFrontmatter(ticket) } },
                onSelectTicket: { selection = $0.id },
                startPrompt: store.startPrompt(for: ticket)
            )
        } else {
            ContentUnavailableView(
                "Ticket No Longer There",
                systemImage: "doc.questionmark",
                description: Text("The file was moved or deleted.")
            )
            .overlay(alignment: .topTrailing) {
                CloseButton { selection = nil }.padding()
            }
        }
    }

}

#Preview("Board with tickets") {
    BoardView(store: PreviewData.store)
        .frame(width: 1400, height: 700)
}

#Preview("New tickets on GitHub") {
    let store = PreviewData.store
    store.remoteHost = PreviewData.github
    store.remoteState = .incoming(PreviewData.remoteStatus())
    store.newFromRemote = [PreviewData.normal.fileURL.lastPathComponent]
    return BoardView(store: store)
        .frame(width: 1400, height: 700)
}

#Preview("Empty board") {
    BoardView(store: PreviewData.emptyStore)
        .frame(width: 1400, height: 500)
}

#Preview("With feedback") {
    BoardView(store: BoardStore(
        backlogURL: PreviewData.backlogURL,
        tickets: PreviewData.tickets,
        pendingTicketIDs: [PreviewData.normal.id],
        notice: PreviewData.successNotice
    ))
    .frame(width: 1400, height: 600)
}
