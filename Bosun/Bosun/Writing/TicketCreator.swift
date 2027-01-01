import Foundation

/// Creates a new ticket as a file, commits and pushes. Never overwrites an existing file.
nonisolated enum TicketCreator {
    enum CreateError: LocalizedError, Equatable {
        case fileExists(String)
        case notReadable(String)

        var errorDescription: String? {
            switch self {
            case .fileExists(let name): String(localized: "\(name) already exists. Bosun reloaded, please create the ticket again.")
            case .notReadable(let reason): String(localized: "The new ticket could not be read back (\(reason)). Please check the file.")
            }
        }
    }

    struct Outcome: Equatable, Sendable {
        let id: String
        let fileURL: URL
        let git: TicketChange.Outcome.GitResult
    }

    /// Assigns the number based on the files on disk (backlog, done, trash), writes the file
    /// via a temporary file in the same folder, checks it with our own parser and commits it.
    /// `reservedIDs`: numbers already taken on the remote but still missing locally.
    static func create(_ draft: NewTicketDraft, in backlogURL: URL, schema: BoardSchema, reservedIDs: [String] = []) throws -> Outcome {
        let folders = [backlogURL] + [schema.doneFolder, schema.trashFolder].compactMap { $0 }.map {
            backlogURL.appending(path: $0, directoryHint: .isDirectory)
        }
        let names = folders.flatMap { (try? FileManager.default.contentsOfDirectory(atPath: $0.path(percentEncoded: false))) ?? [] }
        let id = NewTicketDraft.nextID(prefix: draft.prefix, existing: NewTicketDraft.ids(fromFileNames: names) + reservedIDs)
        let fileName = draft.fileName(id: id)
        let destination = backlogURL.appending(path: fileName)

        let text = TicketTemplate.load(backlogURL: backlogURL).render(draft, id: id)
        let temporary = backlogURL.appending(path: ".\(fileName).bosun-\(UUID().uuidString)")
        try Data(text.utf8).write(to: temporary)
        do {
            // Renaming with moveItem fails if the destination exists: nothing is ever overwritten.
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) { throw CreateError.fileExists(fileName) }
            throw error
        }

        // Read back from disk, so it looks the way the scanner sees it.
        let written = try Data(contentsOf: destination)
        let fingerprint = FileFingerprint(data: written, modificationDate: .now)
        switch TicketParser.parse(text: String(decoding: written, as: UTF8.self), fileURL: destination, isInDoneFolder: false, fingerprint: fingerprint) {
        case .ticket(let ticket) where ticket.ticketID == id && ticket.parseWarning == nil:
            break
        case .ticket(let ticket):
            throw CreateError.notReadable(ticket.parseWarning ?? String(localized: "ID \(ticket.ticketID) instead of \(id)"))
        case .issue(let issue):
            throw CreateError.notReadable(issue.message)
        }

        let git = TicketChange.commit(paths: [destination], message: String(localized: "\(id): new ticket (Bosun)"))
        return Outcome(id: id, fileURL: destination, git: git)
    }

    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    static func createInBackground(
        _ draft: NewTicketDraft, in backlogURL: URL, schema: BoardSchema, reservedIDs: [String] = []
    ) async throws -> Outcome {
        try await Blocking.runThrowing { try create(draft, in: backlogURL, schema: schema, reservedIDs: reservedIDs) }
    }
}
