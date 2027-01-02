import SwiftUI

/// Items in the menu bar. Titles and shortcuts come from `BosunShortcut`.
struct BosunCommands: Commands {
    let projects: ProjectList
    /// Comes from the currently active window, see `ContentView`.
    @FocusedValue(\.openFolder) private var openFolder
    @FocusedValue(\.copyStartPrompt) private var copyStartPrompt
    @FocusedValue(\.undoLastChange) private var undoLastChange
    @FocusedValue(\.findInBoard) private var findInBoard
    @FocusedValue(\.newTicket) private var newTicket
    @FocusedValue(\.toggleSidebar) private var toggleSidebar
    @FocusedValue(\.setupBacklog) private var setupBacklog
    @FocusedValue(\.handOffToClaude) private var handOffToClaude
    @FocusedValue(\.ticketMenu) private var ticketMenu
    @Environment(\.openWindow) private var openWindow
    @AppStorage(ColumnStyle.storageKey) private var columnStyle: ColumnStyle = .color

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Bosun") { openWindow(id: AboutView.windowID) }
            Button("Check for Updates…") { AppUpdater.shared.check() }
                .disabled(!AppUpdater.shared.canCheck)
        }
        CommandGroup(replacing: .newItem) {
            Button(BosunShortcut.newTicket.title) { newTicket?() }
                .keyboardShortcut(.newTicket)
                .disabled(newTicket == nil)
            Button(BosunShortcut.openBacklog.title) { openFolder?() }
                .keyboardShortcut(.openBacklog)
                .disabled(openFolder == nil)
            Button("Set Up Backlog…") { setupBacklog?() }
                .disabled(setupBacklog == nil)
            Button("Scan for Projects Again") { Task { await projects.discover() } }
                .disabled(projects.roots.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(BosunShortcut.undo.title) { undoLastChange?() }
                .keyboardShortcut(.undo)
                .disabled(undoLastChange == nil)
        }
        CommandGroup(after: .textEditing) {
            Button(BosunShortcut.find.title) { findInBoard?() }
                .keyboardShortcut(.find)
                .disabled(findInBoard == nil)
        }
        CommandGroup(after: .pasteboard) {
            Button(BosunShortcut.copyStartPrompt.title) { copyStartPrompt?() }
                .keyboardShortcut(.copyStartPrompt)
                .disabled(copyStartPrompt == nil)
            Button(BosunShortcut.openInClaude.title) { handOffToClaude?() }
                .keyboardShortcut(.openInClaude)
                .disabled(handOffToClaude == nil)
        }
        CommandGroup(replacing: .appSettings) {
            // Settings as a page in the window instead of a separate window.
            Button(BosunShortcut.settings.title) {
                openWindow(id: BosunApp.boardWindowID)
                projects.showSettings()
            }
            .keyboardShortcut(.settings)
        }
        CommandGroup(replacing: .sidebar) {
            Button(BosunShortcut.toggleSidebar.title) { toggleSidebar?() }
                .keyboardShortcut(.toggleSidebar)
                .disabled(toggleSidebar == nil)
        }
        CommandGroup(before: .sidebar) {
            Button(BosunShortcut.back.title) { projects.goBack() }
                .keyboardShortcut(.back)
                .disabled(!projects.canGoBack)
            Button(BosunShortcut.forward.title) { projects.goForward() }
                .keyboardShortcut(.forward)
                .disabled(!projects.canGoForward)
            Divider()
        }
        CommandMenu("Ticket") {
            if let ticketMenu {
                TicketActionsMenu(ticket: ticketMenu.ticket, store: ticketMenu.store)
            } else {
                Button("No Ticket Selected") {}.disabled(true)
            }
        }
        // Help menu: the Help page in the board window, like "Settings…".
        CommandGroup(replacing: .help) {
            Button(BosunShortcut.help.title) {
                openWindow(id: BosunApp.boardWindowID)
                projects.showHelp()
            }
            .keyboardShortcut(.help)
            Button("Welcome to Bosun") {
                openWindow(id: BosunApp.boardWindowID)
                projects.showsWelcome = true
            }
            Divider()
            Link("Bosun on GitHub", destination: AppInfo.repositoryURL)
            Link("Report a Problem", destination: AppInfo.reportProblemURL)
            Link("Suggest an Idea", destination: AppInfo.suggestIdeaURL)
        }
        CommandGroup(after: .toolbar) {
            Picker("Columns", selection: $columnStyle) {
                ForEach(ColumnStyle.allCases) { style in
                    Text(style.label).tag(style)
                }
            }
        }
    }
}

/// Opens the folder dialog in the active window. Callable like a function: `openFolder()`.
struct OpenFolderAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    /// There is only one window and only this one action, so two values always count as equal.
    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

/// Undoes the last change in the active window.
struct UndoAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

extension FocusedValues {
    @Entry var openFolder: OpenFolderAction?
    @Entry var undoLastChange: UndoAction?
    @Entry var findInBoard: FindAction?
    @Entry var newTicket: NewTicketAction?
    @Entry var toggleSidebar: SidebarAction?
    /// Opens "Set Up Backlog…".
    @Entry var setupBacklog: SidebarAction?
    @Entry var handOffToClaude: HandOffAction?
    @Entry var copyStartPrompt: HandOffAction?
    /// The selected ticket, for the "Ticket" menu.
    @Entry var ticketMenu: TicketMenuTarget?
}

/// Puts the focus in the board's search field (⌘F).
struct FindAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

/// Opens the "New Ticket" dialog on the board (⌘N).
struct NewTicketAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

/// Shows or hides the floating sidebar (⌃⌘S).
struct SidebarAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

/// Hands the selected ticket to an agent: copy the start prompt (⇧⌘C) or open it in Claude Desktop (⇧⌘↩).
struct HandOffAction: Equatable {
    let action: () -> Void

    func callAsFunction() { action() }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}
