import Foundation

/// Detects whether Claude is currently working in a project and on which ticket.
///
/// Claude Code writes every session as a transcript to `~/.claude/projects/<repo path>/<session>.jsonl`,
/// in Claude Desktop too. Bosun only reads the modification time and the end of the file.
/// It installs nothing, changes no settings and stores nothing.
nonisolated enum ClaudeActivity {
    struct Snapshot: Equatable, Sendable {
        /// A session in this project was just written to.
        var isActive: Bool
        /// The ticket Claude is probably working on, or `nil` if it isn't clear.
        var ticketID: String?

        static let idle = Snapshot(isActive: false, ticketID: nil)
    }

    /// Toggle in the settings: "Show what Claude is working on".
    static let storageKey = "showsClaudeActivity"
    /// How often Bosun checks.
    static let refreshInterval: Duration = .seconds(5)
    /// And how often when Bosun is not frontmost.
    static let backgroundRefreshInterval: Duration = .seconds(20)

    /// How long after the last write a session counts as active.
    static let activeWindow: TimeInterval = 90
    /// How much of the end of a transcript is searched for ticket IDs.
    static let tailBytes = 64 * 1024

    static var defaultProjectsRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects", directoryHint: .isDirectory)
    }

    /// Folder name Claude Code uses for a repo: every character other than a–z, A–Z, 0–9 becomes "-".
    static func folderName(for repoRoot: URL) -> String {
        let path = repoRoot.standardizedFileURL.path(percentEncoded: false)
        let trimmed = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        return String(trimmed.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
    }

    /// Looks through the transcripts of this repo (and its worktrees under `.claude/worktrees`).
    /// - Parameter inProgress: IDs of the tickets that are currently in progress.
    static func scan(
        repoRoot: URL, inProgress: Set<String>, projectsRoot: URL = defaultProjectsRoot, now: Date = .now
    ) -> Snapshot {
        let base = folderName(for: repoRoot)
        let folders = ((try? FileManager.default.contentsOfDirectory(at: projectsRoot, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent == base || $0.lastPathComponent.hasPrefix(base + "--claude-worktrees-") }

        var active: [(modified: Date, url: URL)] = []
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
            )) ?? []
            for file in files where file.pathExtension == "jsonl" {
                guard let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      isActive(modified: modified, now: now) else { continue }
                active.append((modified, file))
            }
        }
        guard !active.isEmpty else { return .idle }

        // Older active sessions first, the most recently written last: their mentions count the most.
        let mentioned = active.sorted { $0.modified < $1.modified }.flatMap { ids(in: tail(of: $0.url)) }
        return Snapshot(isActive: true, ticketID: pickTicket(mentioned: mentioned, inProgress: inProgress))
    }

    @concurrent
    static func scanInBackground(repoRoot: URL, inProgress: Set<String>) async -> Snapshot {
        scan(repoRoot: repoRoot, inProgress: inProgress)
    }

    static func isActive(modified: Date, now: Date) -> Bool {
        now.timeIntervalSince(modified) <= activeWindow
    }

    /// Ticket IDs like "APP-44" in the order in which they occur.
    static func ids(in text: String) -> [String] {
        text.matches(of: /\b[A-Z]{1,6}-\d{1,4}\b/).map { String($0.output) }
    }

    /// The last mentioned ticket that is in progress. If there is none but exactly one ticket is in progress, that one.
    static func pickTicket(mentioned: [String], inProgress: Set<String>) -> String? {
        if let last = mentioned.last(where: inProgress.contains) { return last }
        return inProgress.count == 1 ? inProgress.first : nil
    }

    /// The last `tailBytes` of a file as text.
    static func tail(of url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > UInt64(tailBytes) ? size - UInt64(tailBytes) : 0)
        return String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    }
}
