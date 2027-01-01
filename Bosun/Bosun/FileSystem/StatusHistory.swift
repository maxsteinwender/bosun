import Foundation

/// Reads all status changes of a backlog from the Git history. Bosun stores nothing for this.
///
/// A single `git log -p` returns all commits with their diffs, oldest first. While going through them,
/// Bosun remembers for each file the last status and whether it is in the trash. If that changes
/// the column, it is a change.
nonisolated enum StatusHistory {
    struct Result: Sendable {
        /// `HEAD` at the time of reading. If it is the same next time, there's no need to read again.
        let head: String
        /// Newest first.
        let changes: [StatusChange]
    }

    /// Marks the start of a commit in the output. Diff lines never start like this.
    static let commitMarker = "##BOSUN\t"

    /// Reads the history, or returns `nil` if `HEAD` hasn't moved since `knownHead`.
    /// Without a Git repo the history is empty.
    static func load(backlogURL: URL, schema: BoardSchema, knownHead: String?) -> Result? {
        guard let head = try? GitClient.run(["rev-parse", "HEAD"], in: backlogURL)
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return knownHead == "" ? nil : Result(head: "", changes: [])
        }
        guard head != knownHead else { return nil }
        let prefix = (try? GitClient.run(["rev-parse", "--show-prefix"], in: backlogURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
        guard let output = try? GitClient.run(
            ["-c", "core.quotePath=false", "log", "-M", "--reverse", "--no-color", "-p", "--unified=0",
             // Independent of the user's Git settings.
             "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/",
             "--format=\(commitMarker)%H%x09%aI%x09%s%x09%(trailers:key=Co-Authored-By,valueonly,separator=;)",
             "--", "."],
            in: backlogURL, timeout: 120
        ) else { return Result(head: head, changes: []) }
        return Result(head: head, changes: parse(output, backlogPrefix: prefix, schema: schema))
    }

    /// On `Blocking` instead of `@concurrent`: waiting for Git blocks and shouldn't occupy the shared thread pool.
    static func loadInBackground(backlogURL: URL, schema: BoardSchema, knownHead: String?) async -> Result? {
        await Blocking.run { load(backlogURL: backlogURL, schema: schema, knownHead: knownHead) }
    }

    /// Who made the commit? Bosun puts "(Bosun)" in the subject, Claude leaves a co-author.
    static func author(subject: String, trailers: String) -> StatusChange.Author {
        if SyncPolicy.isBosunCommit(subject) { return .bosun }
        if trailers.localizedCaseInsensitiveContains("claude") { return .claude }
        return .hand
    }

    // MARK: Evaluating

    private struct FileState {
        var status: String?
        var inTrash = false
        var ticketID: String?
        var title: String?
    }

    private struct Commit {
        let hash: String
        let date: Date
        let author: StatusChange.Author
    }

    /// One file section of a commit.
    private struct FileDiff {
        var oldPath: String?
        var newPath: String?
        var isNew = false
        var isDeleted = false
        var status: String?
        var ticketID: String?
        var title: String?
    }

    /// Evaluates the output of `load`. `backlogPrefix` is the path of the backlog in the repo, e.g. `backlog/`.
    static func parse(_ output: String, backlogPrefix: String, schema: BoardSchema) -> [StatusChange] {
        var states: [String: FileState] = [:]
        var changes: [StatusChange] = []
        var commit: Commit?
        var file: FileDiff?

        func flush() {
            defer { file = nil }
            guard let diff = file, let commit, let path = diff.newPath ?? diff.oldPath,
                  path.hasSuffix(".md") else { return }
            let fileName = (path as NSString).lastPathComponent
            guard !schema.ignoredFileNames.contains(fileName) else { return }
            if diff.isDeleted {
                if let oldPath = diff.oldPath { states[oldPath] = nil }
                return
            }

            let previous = diff.oldPath.flatMap { states.removeValue(forKey: $0) }
            var state = previous ?? FileState()
            if let status = diff.status { state.status = status }
            if let ticketID = diff.ticketID { state.ticketID = ticketID }
            if let title = diff.title { state.title = title }
            state.inTrash = isInTrash(path, prefix: backlogPrefix, schema: schema)
            states[path] = state

            // Without a previous state (and not newly created) no change can be derived.
            guard let after = column(state, schema: schema), diff.isNew || previous != nil else { return }
            let before = previous.flatMap { column($0, schema: schema) }
            guard diff.isNew || (before != nil && before?.id != after.id) else { return }
            changes.append(StatusChange(
                ticketID: state.ticketID ?? TicketParser.ticketID(fromFileName: fileName) ?? fileName,
                title: state.title ?? "",
                fileName: fileName,
                from: before?.id,
                fromTitle: before?.title,
                to: after.id,
                toTitle: after.title,
                date: commit.date,
                author: commit.author,
                commit: commit.hash
            ))
        }

        // Split by code points: for Swift, a Windows line ending is one character and would not match "\n".
        for scalars in output.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = Substring(scalars)
            if line.hasPrefix(commitMarker) {
                flush()
                let parts = line.dropFirst(commitMarker.count).split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false)
                guard parts.count >= 3, let date = try? Date(String(parts[1]), strategy: .iso8601) else {
                    commit = nil
                    continue
                }
                commit = Commit(
                    hash: String(parts[0]),
                    date: date,
                    author: author(subject: String(parts[2]), trailers: parts.count > 3 ? String(parts[3]) : "")
                )
            } else if line.hasPrefix("diff --git ") {
                flush()
                file = FileDiff()
            } else if line.hasPrefix("rename from ") {
                file?.oldPath = String(line.dropFirst("rename from ".count))
            } else if line.hasPrefix("rename to ") {
                file?.newPath = String(line.dropFirst("rename to ".count))
            } else if line.hasPrefix("--- ") {
                let path = path(in: line)
                if path == "/dev/null" { file?.isNew = true } else if file?.oldPath == nil { file?.oldPath = String(path.dropFirst(2)) }
            } else if line.hasPrefix("+++ ") {
                let path = path(in: line)
                if path == "/dev/null" { file?.isDeleted = true } else if file?.newPath == nil { file?.newPath = String(path.dropFirst(2)) }
            } else if line.hasPrefix("+status:"), file?.status == nil {
                // Only the first line counts: the frontmatter comes before the text.
                file?.status = value(line.dropFirst("+status:".count))
            } else if line.hasPrefix("+id:"), file?.ticketID == nil {
                file?.ticketID = value(line.dropFirst("+id:".count))
            } else if line.hasPrefix("+title:"), file?.title == nil {
                file?.title = value(line.dropFirst("+title:".count))
            }
        }
        flush()
        return changes.reversed()
    }

    /// Path of a `---` or `+++` line. Git adds a tab after paths with spaces.
    private static func path(in line: Substring) -> Substring {
        let path = line.dropFirst(4)
        return path.last == "\t" ? path.dropLast() : path
    }

    private static func column(_ state: FileState, schema: BoardSchema) -> BoardSchema.Column? {
        guard let status = state.status else { return nil }
        return state.inTrash ? BoardSchema.trashColumn : schema.column(forStatus: status)
    }

    private static func isInTrash(_ path: String, prefix: String, schema: BoardSchema) -> Bool {
        guard let trashFolder = schema.trashFolder, path.hasPrefix(prefix) else { return false }
        return path.dropFirst(prefix.count).split(separator: "/").first.map(String.init) == trashFolder
    }

    /// Value of a frontmatter line without spaces and quotes.
    private static func value(_ raw: Substring) -> String {
        var text = FrontmatterEditor.splitComment(String(raw)).value
        if text.count >= 2, let first = text.first, first == "\"" || first == "'", text.last == first {
            text = String(text.dropFirst().dropLast())
        }
        return text
    }
}
