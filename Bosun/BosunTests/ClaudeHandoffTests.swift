import Foundation
import Testing
@testable import Bosun

@MainActor
struct ClaudeHandoffTests {
    private let root = URL(filePath: "/Users/robin/Claude Code Projects/über-repo", directoryHint: .isDirectory)

    @Test func promptUsesTicketCommandWhenAvailable() {
        var ticket = PreviewData.ticket("APP-44", "Title")
        ticket = Ticket(ticketID: ticket.ticketID, title: ticket.title, status: "open", mode: nil, severity: nil, target: nil,
                        source: nil, blockedBy: [], body: "", fileURL: root.appending(path: "backlog/APP-44-faq.md"),
                        isInDoneFolder: false, fingerprint: ticket.fingerprint)
        #expect(ClaudeHandoff.prompt(for: ticket, repoRoot: root, hasTicketCommand: true) == "/ticket APP-44")
        #expect(ClaudeHandoff.agentPrompt(for: ticket, repoRoot: root, hasTicketCommand: true)
                == "Work on ticket APP-44 (backlog/APP-44-faq.md) following the steps in .claude/commands/ticket.md.")
        #expect(ClaudeHandoff.prompt(for: ticket, repoRoot: root, hasTicketCommand: false)
                == "Work on ticket APP-44 (backlog/APP-44-faq.md) following the rules in backlog/README.md.")
    }

    @Test func urlEncodesEverything() throws {
        let url = try #require(ClaudeHandoff.url(prompt: "/ticket APP-44", folder: root))
        #expect(url.absoluteString == "claude://code/new?q=%2Fticket%20APP-44&folder=%2FUsers%2Frobin%2FClaude%20Code%20Projects%2F%C3%BCber-repo")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.queryItems?.first { $0.name == "folder" }?.value == "/Users/robin/Claude Code Projects/über-repo")
        #expect(components.queryItems?.first { $0.name == "q" }?.value == "/ticket APP-44")
    }

    @Test func detectsTicketCommandAndSkipsDoneAndTrash() throws {
        let repo = try TemporaryBacklog()
        #expect(!ClaudeHandoff.hasTicketCommand(repoRoot: repo.url))
        try repo.write(".claude/commands/ticket.md", "# ticket")
        #expect(ClaudeHandoff.hasTicketCommand(repoRoot: repo.url))

        #expect(ClaudeHandoff.canHandOff(PreviewData.ticket("A-1", "x", status: "open"), schema: .standard))
        #expect(!ClaudeHandoff.canHandOff(PreviewData.ticket("A-1", "x", status: "done"), schema: .standard))
        #expect(!ClaudeHandoff.canHandOff(PreviewData.trashed, schema: .standard))
    }
}
