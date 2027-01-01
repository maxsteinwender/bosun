import SwiftUI

/// All of Bosun's keyboard shortcuts in one place. Menus, buttons and tooltips read from here,
/// and the Help page lists them. That way Help can never show an outdated shortcut.
nonisolated enum BosunShortcut: String, CaseIterable, Identifiable, Sendable {
    case newTicket, openBacklog
    case undo, find
    case back, forward, toggleSidebar
    case reload
    case copyStartPrompt, openInClaude
    case settings, help
    case showBosun, quit

    /// Where the shortcut lives. Order = order on the Help page.
    enum Group: String, CaseIterable, Identifiable, Sendable {
        case file, edit, view, board, claude, app, menuBar

        var id: String { rawValue }

        var title: String {
            switch self {
            case .file: String(localized: "File")
            case .edit: String(localized: "Edit")
            case .view: String(localized: "View")
            case .board: "Board"
            case .claude: "Claude"
            case .app: "Bosun"
            case .menuBar: String(localized: "Menu Bar Icon")
            }
        }

        var shortcuts: [BosunShortcut] { BosunShortcut.allCases.filter { $0.group == self } }
    }

    var id: String { rawValue }

    /// Name of the menu item or button.
    var title: String {
        switch self {
        case .newTicket: String(localized: "New Ticket…")
        case .openBacklog: String(localized: "Open Backlog…")
        case .undo: String(localized: "Undo")
        case .find: String(localized: "Search the Board")
        case .back: String(localized: "Back")
        case .forward: String(localized: "Forward")
        case .toggleSidebar: String(localized: "Show or Hide Sidebar")
        case .reload: String(localized: "Reload")
        case .copyStartPrompt: String(localized: "Copy Start Prompt")
        case .openInClaude: String(localized: "Open in Claude Desktop")
        case .settings: String(localized: "Settings…")
        case .help: String(localized: "Bosun Help")
        case .showBosun: String(localized: "Open Bosun")
        case .quit: String(localized: "Quit Bosun")
        }
    }

    var group: Group {
        switch self {
        case .newTicket, .openBacklog: .file
        case .undo, .find: .edit
        case .back, .forward, .toggleSidebar: .view
        case .reload: .board
        case .copyStartPrompt, .openInClaude: .claude
        case .settings, .help: .app
        case .showBosun, .quit: .menuBar
        }
    }

    var key: KeyEquivalent {
        switch self {
        case .newTicket: "n"
        case .openBacklog: "o"
        case .undo: "z"
        case .find: "f"
        case .back: "["
        case .forward: "]"
        case .toggleSidebar: "s"
        case .reload: "r"
        case .copyStartPrompt: "c"
        case .openInClaude: .return
        case .settings: ","
        case .help: "?"
        case .showBosun: "b"
        case .quit: "q"
        }
    }

    var modifiers: EventModifiers {
        switch self {
        case .copyStartPrompt, .openInClaude: [.command, .shift]
        case .toggleSidebar: [.command, .control]
        default: .command
        }
    }

    var keyboardShortcut: KeyboardShortcut { KeyboardShortcut(key, modifiers: modifiers) }

    /// Displayed like in macOS menus: "⌘N", "⇧⌘C", "⌃⌘S", "⇧⌘↩".
    var label: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + Self.keyLabel(key)
    }

    private static func keyLabel(_ key: KeyEquivalent) -> String {
        switch key {
        case .return: "↩"
        case .escape: "⎋"
        case .delete: "⌫"
        case .space: String(localized: "Space")
        default: String(key.character).uppercased()
        }
    }
}

extension View {
    /// `.keyboardShortcut` from the shared list.
    func keyboardShortcut(_ shortcut: BosunShortcut) -> some View {
        keyboardShortcut(shortcut.keyboardShortcut)
    }
}
