import Foundation

/// Result of the last sync with the remote, for the sidebar and the banner above the board.
nonisolated enum RemoteState: Equatable, Sendable {
    /// Not checked yet, or the repo has no remote.
    case unknown
    case upToDate
    /// Something is incoming that Bosun won't pull on its own: notice with a button.
    case incoming(RemoteStatus)
    /// Locally modified files are in the way (relative to the repo root).
    case blocked(paths: [String], status: RemoteStatus)
    /// Pulling failed, with Git's reason.
    case updateFailed(reason: String, status: RemoteStatus)
    /// There are commits both locally and on the remote that Bosun won't combine on its own.
    case diverged(SyncPolicy.MergeProblem, status: RemoteStatus)
    /// Fetch failed: offline, server gone or not signed in.
    case unreachable(reason: String, needsSignIn: Bool)

    /// The state of the remote, as long as something is waiting there.
    var waiting: RemoteStatus? {
        switch self {
        case .incoming(let status), .blocked(_, let status), .updateFailed(_, let status), .diverged(_, let status): status
        case .unknown, .upToDate, .unreachable: nil
        }
    }

    /// Is a sign-in missing? Git words this differently depending on protocol (HTTPS, SSH) and server.
    static func needsSignIn(_ output: String) -> Bool {
        let signs = [
            "Authentication failed", "Permission denied", "could not read Username", "could not read Password",
            "terminal prompts disabled", "Host key verification failed", "Repository not found", "returned error: 403",
            "returned error: 401",
        ]
        return signs.contains { output.localizedCaseInsensitiveContains($0) }
    }

    /// Last meaningful line from Git, without the leading "fatal:". Empty means: timeout, Git said nothing.
    static func reason(from output: String) -> String {
        let line = output.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty } ?? ""
        let trimmed = ["fatal: ", "error: ", "ssh: "].reduce(line) { text, prefix in
            text.hasPrefix(prefix) ? String(text.dropFirst(prefix.count)) : text
        }
        return trimmed.isEmpty ? String(localized: "no response") : trimmed
    }
}
