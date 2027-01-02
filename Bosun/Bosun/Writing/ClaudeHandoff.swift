import Foundation

/// "Hand off to Claude": builds the link that opens Claude Desktop with a new Claude Code session
/// in the repo, with the prompt already filled in. The user sends it themselves.
///
/// Format per the Help Center ("Open Claude Desktop with a link"): `claude://code/new?q=<prompt>&folder=<path>`.
/// Claude Desktop asks every time whether it may use folders that come from links.
nonisolated enum ClaudeHandoff {
    /// Does the repo have its own `/ticket` command for Claude Code?
    static func hasTicketCommand(repoRoot: URL) -> Bool {
        FileManager.default.fileExists(atPath: repoRoot.appending(path: ".claude/commands/ticket.md").path(percentEncoded: false))
    }

    /// Prompt for Claude Code: `/ticket APP-44` if the command exists, otherwise the one for any agent.
    static func prompt(for ticket: Ticket, repoRoot: URL, hasTicketCommand: Bool) -> String {
        hasTicketCommand ? "/ticket \(ticket.ticketID)" : agentPrompt(for: ticket, repoRoot: repoRoot, hasTicketCommand: false)
    }

    /// Prompt for any agent, e.g. Codex, which doesn't know `/ticket`: names the file and where the steps or rules are.
    static func agentPrompt(for ticket: Ticket, repoRoot: URL, hasTicketCommand: Bool) -> String {
        let relative = relativePath(of: ticket.fileURL, in: repoRoot)
        if hasTicketCommand {
            return String(localized: "Work on ticket \(ticket.ticketID) (\(relative)) following the steps in .claude/commands/ticket.md.")
        }
        return String(localized: "Work on ticket \(ticket.ticketID) (\(relative)) following the rules in backlog/README.md.")
    }

    static func url(prompt: String, folder: URL) -> URL? {
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        let trimmed = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        // File paths often store "ü" decomposed (u + dots); the link gets the usual composed form.
        let folderPath = trimmed.precomposedStringWithCanonicalMapping
        return URL(string: "claude://code/new?q=\(encode(prompt))&folder=\(encode(folderPath))")
    }

    /// Done tickets and the trash are not handed over.
    static func canHandOff(_ ticket: Ticket, schema: BoardSchema) -> Bool {
        !ticket.isInTrash && ticket.status != schema.doneStatus
    }

    /// Everything except A-Z, a-z, 0-9 and `-._~` is encoded, including `/`, `&`, `=` and spaces.
    static func encode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"))
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func relativePath(of url: URL, in root: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let rootPath = root.standardizedFileURL.path(percentEncoded: false)
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : url.lastPathComponent
    }
}
