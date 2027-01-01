import Foundation

/// Safely writes a frontmatter change into the ticket file and moves it if needed.
nonisolated enum TicketWriter {
    enum WriteError: LocalizedError, Equatable {
        case changedOnDisk(ticketID: String)
        case destinationExists(fileName: String)
        case noFrontmatter(ticketID: String)
        case notUTF8(ticketID: String)

        var errorDescription: String? {
            switch self {
            case .changedOnDisk(let id):
                String(localized: "\(id) has changed in the meantime. Bosun reloaded, please try again.")
            case .destinationExists(let name):
                String(localized: "The target folder already contains a file \(name). Nothing was changed.")
            case .noFrontmatter(let id):
                String(localized: "\(id) no longer has readable frontmatter. Nothing was changed.")
            case .notUTF8(let id):
                String(localized: "\(id) is not UTF-8 encoded. Nothing was changed.")
            }
        }
    }

    /// - Parameters:
    ///   - field: Frontmatter field, `nil` means only move, content stays unchanged (e.g. trash).
    ///   - destinationFolder: New folder for the file, `nil` if it stays where it is.
    /// - Returns: The path where the file is afterwards.
    @discardableResult
    static func write(field: String?, value: String, to ticket: Ticket, moveTo destinationFolder: URL? = nil) throws -> URL {
        let url = ticket.fileURL

        // 1. Has someone changed the file since it was loaded?
        let data = try Data(contentsOf: url)
        guard FileFingerprint(data: data, modificationDate: .distantPast).sha256 == ticket.fingerprint.sha256 else {
            throw WriteError.changedOnDisk(ticketID: ticket.ticketID)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw WriteError.notUTF8(ticketID: ticket.ticketID)
        }

        // 2. Change just the one line (or nothing at all if only moving).
        var newText: String?
        if let field {
            do {
                newText = try FrontmatterEditor.setField(field, to: value, in: text)
            } catch {
                throw WriteError.noFrontmatter(ticketID: ticket.ticketID)
            }
        }

        // Check the destination before anything is written.
        let destination = destinationFolder?.appending(path: url.lastPathComponent)
        if let destination, FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
            throw WriteError.destinationExists(fileName: url.lastPathComponent)
        }

        // 3. Replace atomically: first a hidden temporary file next to it, then swap.
        if let newText {
            let temporary = url.deletingLastPathComponent().appending(path: ".bosun-\(UUID().uuidString).tmp")
            do {
                try Data(newText.utf8).write(to: temporary)
                _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                throw error
            }
        }

        // 4. Move, e.g. to done/.
        guard let destinationFolder, let destination else { return url }
        try FileManager.default.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }
}
