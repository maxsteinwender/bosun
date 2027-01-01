import Foundation
import Yams

/// Reads `backlog/board.yml`, the schema of a repo. Example:
///
/// ```yaml
/// columns:
///   - { status: blocked, title: Blocked, symbol: hand.raised, color: red }
///   - { status: open, title: Open, color: green }
/// done: { status: done, folder: done }   # folder optional: without it, done tickets stay in the folder
/// trash: { folder: trash }
/// transitions: any            # default; or a list: - { from: review, to: done }
/// ```
nonisolated enum BoardFile {
    static let fileName = "board.yml"

    struct FormatError: LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { "board.yml: \(message)" }
    }

    /// The schema for a backlog folder: from `board.yml`, otherwise `fallback`.
    /// If the file is broken, there is also a notice and `fallback` applies.
    static func load(in backlogURL: URL, fallback: BoardSchema) -> (schema: BoardSchema, issue: LoadIssue?) {
        let url = backlogURL.appending(path: fileName)
        guard let data = try? Data(contentsOf: url) else {
            let isCommandDriven = fallback == .standard && hasTicketCommand(near: backlogURL)
            return (isCommandDriven ? .commandDriven : fallback, nil)
        }
        do {
            let text = String(decoding: data, as: UTF8.self)
            return (try parse(text, fallback: fallback), nil)
        } catch {
            let message = (error as? FormatError)?.errorDescription ?? String(localized: "board.yml is not valid YAML: \(error.localizedDescription)")
            return (fallback, LoadIssue(fileURL: url, message: String(localized: "\(message) Using the standard columns.")))
        }
    }

    /// Does a `/ticket` command drive the status in this backlog's repo? The backlog is in the root or under `docs/`.
    private static func hasTicketCommand(near backlogURL: URL) -> Bool {
        let parent = backlogURL.deletingLastPathComponent()
        let repo = parent.lastPathComponent == "docs" ? parent.deletingLastPathComponent() : parent
        return ClaudeHandoff.hasTicketCommand(repoRoot: repo)
    }

    static func parse(_ text: String, fallback: BoardSchema) throws -> BoardSchema {
        let raw = try YAMLDecoder().decode(Raw.self, from: text)
        guard let rawColumns = raw.columns, !rawColumns.isEmpty else {
            throw FormatError(message: String(localized: "`columns` is missing or empty."))
        }
        let columns = rawColumns.map {
            BoardSchema.Column(
                id: $0.status,
                title: $0.title ?? $0.status,
                symbol: $0.symbol ?? "circle",
                color: $0.color ?? "gray",
                collapsed: $0.collapsed ?? false
            )
        }
        let ids = Set(columns.map(\.id))
        guard ids.count == columns.count else { throw FormatError(message: String(localized: "A status appears twice in `columns`.")) }

        var transitions: [BoardSchema.Transition] = []
        var any = false
        switch raw.transitions {
        case .any: any = true
        case .list(let list):
            for item in list {
                guard ids.contains(item.from), ids.contains(item.to) else {
                    throw FormatError(message: String(localized: "The transition \(item.from) → \(item.to) names a column that does not exist."))
                }
                transitions.append(BoardSchema.Transition(from: item.from, to: item.to))
            }
        case nil: any = true   // Nothing specified means: nothing forbidden.
        }

        return BoardSchema(
            columns: columns,
            doneFolder: raw.done?.folder,
            doneStatus: raw.done?.status,
            trashFolder: raw.trash?.folder,
            ignoredFileNames: Set(raw.ignore ?? []).union(fallback.ignoredFileNames),
            transitions: transitions,
            allowsAnyTransition: any
        )
    }

    // MARK: Raw format of the file

    private struct Raw: Decodable {
        var columns: [RawColumn]?
        var done: RawDone?
        var trash: RawTrash?
        var transitions: RawTransitions?
        var ignore: [String]?
    }

    private struct RawColumn: Decodable {
        var status: String
        var title: String?
        var symbol: String?
        var color: String?
        var collapsed: Bool?
    }

    /// `folder` is optional: without a folder, done tickets stay where they are.
    private struct RawDone: Decodable {
        var status: String
        var folder: String?
    }

    private struct RawTrash: Decodable {
        var folder: String
    }

    private struct RawTransition: Decodable {
        var from: String
        var to: String
    }

    /// `transitions: any` or a list of changes.
    private enum RawTransitions: Decodable {
        case any
        case list([RawTransition])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let word = try? container.decode(String.self) {
                guard word == "any" else { throw FormatError(message: String(localized: "`transitions` must be `any` or a list.")) }
                self = .any
            } else {
                self = .list(try container.decode([RawTransition].self))
            }
        }
    }
}
