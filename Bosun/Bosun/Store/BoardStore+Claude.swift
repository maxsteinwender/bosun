import AppKit
import OSLog

/// Handing a ticket over to Claude or another agent.
extension BoardStore {
    /// Root of the repo Claude should work in; without Git, the folder above the backlog.
    var claudeFolder: URL? { repoRoot ?? backlogURL?.deletingLastPathComponent() }

    func canHandOffToClaude(_ ticket: Ticket) -> Bool {
        claudeFolder != nil && ClaudeHandoff.canHandOff(ticket, schema: schema)
    }

    /// The start prompt to copy for this ticket. Works in any agent.
    func startPrompt(for ticket: Ticket) -> String? {
        guard let folder = claudeFolder, canHandOffToClaude(ticket) else { return nil }
        return ClaudeHandoff.agentPrompt(for: ticket, repoRoot: folder, hasTicketCommand: ClaudeHandoff.hasTicketCommand(repoRoot: folder))
    }

    /// Copies the start prompt, to paste into a running agent session (more common than starting a new one).
    func copyStartPrompt(_ ticket: Ticket) {
        guard let prompt = startPrompt(for: ticket) else { return }
        Pasteboard.copy(prompt)
        notice = Notice(kind: .success, text: String(localized: "Start prompt for \(ticket.ticketID) copied. Paste it into your agent (⌘V)."))
    }

    /// Opens Claude Desktop with the prompt for this ticket. If that fails, the prompt goes to the clipboard.
    func handOffToClaude(_ ticket: Ticket) {
        guard let folder = claudeFolder, canHandOffToClaude(ticket) else { return }
        let prompt = ClaudeHandoff.prompt(for: ticket, repoRoot: folder, hasTicketCommand: ClaudeHandoff.hasTicketCommand(repoRoot: folder))
        if let url = ClaudeHandoff.url(prompt: prompt, folder: folder), NSWorkspace.shared.open(url) {
            notice = Notice(kind: .success, text: String(localized: "\(ticket.ticketID) opened in Claude. Confirm the folder and send."))
            Self.log.notice("Handed over to Claude: \(ticket.ticketID, privacy: .public)")
        } else {
            Pasteboard.copy(prompt)
            notice = Notice(kind: .warning, text: String(localized: "Claude Desktop could not be opened. The prompt is on the clipboard, paste it into Claude (⌘V)."))
        }
    }
}
