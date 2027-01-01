import Foundation

/// Sets up a backlog in a folder: creates the missing templates and commits exactly those.
/// Existing files stay unchanged, nothing is ever overwritten.
nonisolated enum BacklogInstaller {
    enum InstallError: LocalizedError, Equatable {
        case missingTemplate(String)
        case nothingToDo

        var errorDescription: String? {
            switch self {
            case .missingTemplate(let name): String(localized: "The template \(name) is missing from the app. Please reinstall Bosun.")
            case .nothingToDo: String(localized: "All files already exist. Bosun changed nothing.")
            }
        }
    }

    struct Outcome: Equatable, Sendable {
        /// Created files, relative to the folder.
        let created: [String]
        /// Already there and left unchanged.
        let skipped: [String]
        let git: TicketChange.Outcome.GitResult
        /// The backlog folder as the project list expects it.
        let backlogURL: URL
    }

    /// Which of the files already exist in the folder.
    static func existing(in folder: URL) -> Set<String> {
        Set(BacklogSetup.files.map(\.path).filter {
            FileManager.default.fileExists(atPath: folder.appending(path: $0).path(percentEncoded: false))
        })
    }

    static func install(_ setup: BacklogSetup, in folder: URL, bundle: Bundle = .main) throws -> Outcome {
        // Read all templates first: if one is missing, nothing is written at all.
        var contents: [(BacklogSetup.File, String)] = []
        for file in BacklogSetup.files {
            guard let content = setup.content(of: file, bundle: bundle) else { throw InstallError.missingTemplate(file.resource) }
            contents.append((file, content))
        }

        var created: [URL] = []
        var skipped: [String] = []
        for (file, content) in contents {
            let destination = folder.appending(path: file.path)
            let directory = destination.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let temporary = directory.appending(path: ".\(destination.lastPathComponent).bosun-\(UUID().uuidString)")
            try Data(content.utf8).write(to: temporary)
            do {
                // As with a new ticket: moveItem fails if the destination exists.
                try FileManager.default.moveItem(at: temporary, to: destination)
                created.append(destination)
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                guard FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else { throw error }
                skipped.append(file.path)
            }
        }
        guard !created.isEmpty else { throw InstallError.nothingToDo }

        let git = TicketChange.commit(paths: created, message: String(localized: "Backlog set up (Bosun, prefix \(setup.prefix))"))
        return Outcome(
            created: created.map { relativePath(of: $0, in: folder) },
            skipped: skipped,
            git: git,
            backlogURL: folder.appending(path: "backlog", directoryHint: .isDirectory)
        )
    }

    /// On `Blocking` instead of `@concurrent`: Git blocks while waiting and must not tie up the shared thread pool.
    static func installInBackground(_ setup: BacklogSetup, in folder: URL) async throws -> Outcome {
        try await Blocking.runThrowing { try install(setup, in: folder) }
    }

    @concurrent
    static func existingInBackground(in folder: URL) async -> Set<String> {
        existing(in: folder)
    }

    private static func relativePath(of url: URL, in folder: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let root = folder.standardizedFileURL.path(percentEncoded: false)
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : url.lastPathComponent
    }
}
