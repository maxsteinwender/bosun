import Foundation

/// Result of a scan: all readable tickets and all files that weren't tickets.
nonisolated struct ScanResult: Equatable, Sendable {
    var tickets: [Ticket]
    var issues: [LoadIssue]
    /// The schema that applies to this folder: from `board.yml` or the one passed in.
    var schema: BoardSchema = .standard
    /// Template for new tickets from the backlog's README. Read in the background, like the tickets.
    var template: TicketTemplate = .standard
    /// No backlog has been set up here yet: no `board.yml`, no tickets, no read errors.
    /// Bosun then shows the setup page instead of the board.
    var needsSetup = false
    /// A repo that wasn't set up yet has meanwhile got a `backlog/`, e.g. through the install prompt.
    var relocatedBacklog: URL?
}

/// Reads a backlog folder: `backlog/*.md` and `backlog/<doneFolder>/*.md`.
/// Subfolders like `sources/` and files like `README.md` are skipped.
nonisolated enum BacklogScanner {
    /// Reads synchronously. Throws only if the backlog folder itself is not readable.
    /// - Parameter fallback: schema to use if the folder has no `board.yml`.
    static func scan(backlogURL: URL, schema fallback: BoardSchema) throws -> ScanResult {
        let (schema, schemaIssue) = BoardFile.load(in: backlogURL, fallback: fallback)
        var result = ScanResult(tickets: [], issues: schemaIssue.map { [$0] } ?? [], schema: schema)
        result.template = TicketTemplate.load(backlogURL: backlogURL)

        try collect(in: backlogURL, isDoneFolder: false, schema: schema, into: &result)

        if let doneFolder = schema.doneFolder {
            let doneURL = backlogURL.appending(path: doneFolder, directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: doneURL.path(percentEncoded: false)) {
                try collect(in: doneURL, isDoneFolder: true, schema: schema, into: &result)
                if let doneStatus = schema.doneStatus {
                    DoneDates.apply(to: &result.tickets, doneFolder: doneURL, doneStatus: doneStatus)
                }
            }
        }

        if let trashFolder = schema.trashFolder {
            let trashURL = backlogURL.appending(path: trashFolder, directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: trashURL.path(percentEncoded: false)) {
                let before = result.tickets.count
                try collect(in: trashURL, isDoneFolder: false, schema: schema, into: &result)
                for index in before..<result.tickets.count {
                    result.tickets[index].isInTrash = true
                }
            }
        }
        return result
    }

    /// Like `scan`, but first detects whether a backlog has been set up here at all.
    ///
    /// A repo without `backlog/` isn't read at all: otherwise `README.md`, `CLAUDE.md` and all
    /// the other Markdown files of the repo would show up as read errors on the board.
    static func load(backlogURL: URL, schema fallback: BoardSchema) throws -> ScanResult {
        if isFolderWithoutBacklog(backlogURL, schema: fallback) {
            var result = ScanResult(tickets: [], issues: [], schema: fallback, needsSetup: true)
            let resolved = resolveBacklogFolder(backlogURL)
            if resolved.standardizedFileURL != backlogURL.standardizedFileURL { result.relocatedBacklog = resolved }
            return result
        }
        var result = try scan(backlogURL: backlogURL, schema: fallback)
        // An empty `backlog/` folder isn't set up yet either. With read errors, however, it is
        // a real backlog with broken files, so the warning stays.
        result.needsSetup = !ProjectDiscovery.hasBoardFile(backlogURL) && result.tickets.isEmpty && result.issues.isEmpty
        return result
    }

    /// An existing folder that is neither named `backlog` nor is `docs/tickets`, and contains neither `board.yml` nor
    /// tickets, not even in done or trash. That's what a repo looks like that was added
    /// before it had a backlog.
    static func isFolderWithoutBacklog(_ url: URL, schema: BoardSchema = .standard) -> Bool {
        guard url.lastPathComponent != "backlog", !ProjectDiscovery.isTicketsFolder(url), isDirectory(url) else { return false }
        let folders = [url] + [schema.doneFolder, schema.trashFolder].compactMap { $0 }.map {
            url.appending(path: $0, directoryHint: .isDirectory)
        }
        return !folders.contains(where: ProjectDiscovery.containsTickets)
    }

    /// `load` in the background, so the UI doesn't freeze while reading.
    /// On `Blocking`: the scan gets done dates via Git (`DoneDates`), which shouldn't occupy the shared thread pool.
    static func loadInBackground(backlogURL: URL, schema: BoardSchema) async throws -> ScanResult {
        try await Blocking.runThrowing { try load(backlogURL: backlogURL, schema: schema) }
    }

    /// `resolveBacklogFolder` in the background. Any file access under ~/Documents may wait for the
    /// macOS privacy prompt, which must never hit the main thread.
    @concurrent
    static func resolveBacklogFolderInBackground(_ url: URL) async -> URL {
        resolveBacklogFolder(url)
    }

    /// If someone picks the repo folder instead of `backlog/`, we take the `backlog/` subfolder.
    /// If that is missing, `docs/backlog/` counts, but only if it really contains tickets or a `board.yml`.
    /// After that `docs/tickets/`, but only with a `board.yml`.
    static func resolveBacklogFolder(_ url: URL) -> URL {
        guard url.lastPathComponent != "backlog", !ProjectDiscovery.isTicketsFolder(url) else { return url }
        let nested = url.appending(path: "backlog", directoryHint: .isDirectory)
        if isDirectory(nested) { return nested }
        let docs = url.appending(path: "docs/backlog", directoryHint: .isDirectory)
        if isDirectory(docs), ProjectDiscovery.containsTickets(docs) { return docs }
        let tickets = url.appending(path: "docs/tickets", directoryHint: .isDirectory)
        if ProjectDiscovery.isTicketsFolder(tickets) { return tickets }
        return url
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func collect(
        in folder: URL, isDoneFolder: Bool, schema: BoardSchema, into result: inout ScanResult
    ) throws {
        let files = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        for fileURL in files where fileURL.pathExtension.lowercased() == "md" {
            guard !schema.ignoredFileNames.contains(fileURL.lastPathComponent) else { continue }

            do {
                let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
                guard values.isRegularFile == true else { continue }

                let data = try Data(contentsOf: fileURL)
                guard let text = String(data: data, encoding: .utf8) else {
                    result.issues.append(LoadIssue(fileURL: fileURL, message: String(localized: "The file is not UTF-8 encoded.")))
                    continue
                }

                let fingerprint = FileFingerprint(
                    data: data,
                    modificationDate: values.contentModificationDate ?? .distantPast
                )
                switch TicketParser.parse(text: text, fileURL: fileURL, isInDoneFolder: isDoneFolder, fingerprint: fingerprint) {
                case .ticket(let ticket): result.tickets.append(ticket)
                case .issue(let issue): result.issues.append(issue)
                }
            } catch {
                result.issues.append(LoadIssue(fileURL: fileURL, message: String(localized: "Not readable: \(error.localizedDescription)")))
            }
        }
    }
}
