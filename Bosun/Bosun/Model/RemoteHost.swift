import Foundation

/// Where a repo pushes to, read from the remote address. Bosun needs no sign-in of its own:
/// the address is in `.git/config`, and pulling and pushing use the Mac's Git credentials.
nonisolated struct RemoteHost: Equatable, Sendable {
    enum Provider: Equatable, Sendable {
        case github, gitlab
        /// Another server, e.g. a self-hosted Gitea.
        case other
        /// A folder on this Mac (e.g. a bare repo in tests).
        case local
    }

    let provider: Provider
    /// Server name without port, empty for `.local`.
    let host: String
    /// Path on the server without `.git`, e.g. `acme/acme-website`. For `.local` the folder.
    let path: String

    /// Name of the place in texts when the remote has no server name.
    static let unnamedPlace = String(localized: "the remote")

    /// What the place is called in texts: "3 new tickets on GitHub".
    var placeName: String {
        switch provider {
        case .github: "GitHub"
        case .gitlab: "GitLab"
        case .other: host
        case .local: Self.unnamedPlace
        }
    }

    /// Name for menus: "Open on GitHub", for other servers the server name.
    var displayName: String {
        provider == .local ? "Remote" : placeName
    }

    /// Repo page in the browser. Doesn't exist for a local folder.
    var webURL: URL? {
        guard provider != .local, !host.isEmpty, !path.isEmpty else { return nil }
        return URL(string: "https://\(host)/\(path)")
    }

    /// Reads HTTPS, SSH and scp syntax as well as local paths. `nil` for an empty address.
    static func parse(_ remoteURL: String) -> RemoteHost? {
        let address = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return nil }

        if address.hasPrefix("/") || address.hasPrefix("file://") || address.hasPrefix("~") {
            let folder = address.hasPrefix("file://") ? String(address.dropFirst("file://".count)) : address
            return RemoteHost(provider: .local, host: "", path: folder)
        }

        let host: String
        let path: String
        if let url = URL(string: address), let scheme = url.scheme, ["https", "http", "ssh", "git"].contains(scheme), let urlHost = url.host() {
            host = urlHost
            path = url.path(percentEncoded: false)
        } else if let colon = address.firstIndex(of: ":"), !address[..<colon].contains("/") {
            // scp syntax: git@github.com:owner/repo.git
            let userAndHost = address[..<colon]
            host = String(userAndHost.split(separator: "@").last ?? userAndHost)
            path = String(address[address.index(after: colon)...])
        } else {
            return RemoteHost(provider: .local, host: "", path: address)
        }

        var trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.hasSuffix(".git") { trimmed.removeLast(4) }
        let lowerHost = host.lowercased()
        let provider: Provider = lowerHost == "github.com" || lowerHost.hasSuffix(".github.com") ? .github
            : lowerHost.contains("gitlab") ? .gitlab
            : .other
        return RemoteHost(provider: provider, host: lowerHost, path: trimmed)
    }
}
