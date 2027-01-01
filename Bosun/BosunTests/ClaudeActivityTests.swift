import Foundation
import Testing
@testable import Bosun

struct ClaudeActivityTests {
    @Test func folderNameMatchesClaudeCode() {
        let root = URL(filePath: "/Users/robin/Documents/Claude Code Projects/apps/bosun")
        #expect(ClaudeActivity.folderName(for: root) == "-Users-robin-Documents-Claude-Code-Projects-apps-bosun")
        #expect(ClaudeActivity.folderName(for: URL(filePath: "/tmp/Über uns/")) == "-tmp--ber-uns")
    }

    @Test func idsInOrder() {
        #expect(ClaudeActivity.ids(in: "erst APP-44, dann BOS-07 und \\\"LIB-13\\\"; nicht abc-1 oder X-12345") == ["APP-44", "BOS-07", "LIB-13"])
    }

    @Test func pickTicket() {
        #expect(ClaudeActivity.pickTicket(mentioned: ["APP-44", "APP-60", "APP-12"], inProgress: ["APP-44", "APP-60"]) == "APP-60")
        #expect(ClaudeActivity.pickTicket(mentioned: ["APP-1"], inProgress: ["APP-9"]) == "APP-9")   // the only one in progress
        #expect(ClaudeActivity.pickTicket(mentioned: [], inProgress: ["APP-9", "APP-8"]) == nil)
    }

    @Test func scanSeesRecentTranscriptsOnly() throws {
        let home = try TemporaryBacklog()
        let repo = URL(filePath: "/Users/robin/Projekte/repo")
        let folder = ClaudeActivity.folderName(for: repo)
        try home.write("\(folder)/alt.jsonl", "{\"text\":\"APP-1\"}\n")
        try home.write("\(folder)/neu.jsonl", "{\"text\":\"/ticket APP-44\"}\n{\"text\":\"APP-60 erwähnt\"}\n")
        try home.write("\(folder)--claude-worktrees-x/wt.jsonl", "{\"text\":\"APP-60\"}\n")
        try home.write("-Users-robin-Projekte-repo2/fremd.jsonl", "APP-60")
        let now = Date.now
        func touch(_ path: String, secondsAgo: TimeInterval) throws {
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-secondsAgo)], ofItemAtPath: home.url.appending(path: path).path(percentEncoded: false))
        }
        try touch("\(folder)/alt.jsonl", secondsAgo: 600)
        try touch("\(folder)/neu.jsonl", secondsAgo: 30)
        try touch("\(folder)--claude-worktrees-x/wt.jsonl", secondsAgo: 60)

        let snapshot = ClaudeActivity.scan(repoRoot: repo, inProgress: ["APP-44"], projectsRoot: home.url, now: now)
        #expect(snapshot == .init(isActive: true, ticketID: "APP-44"))

        let later = ClaudeActivity.scan(repoRoot: repo, inProgress: ["APP-44"], projectsRoot: home.url, now: now.addingTimeInterval(300))
        #expect(later == .idle)
    }
}
