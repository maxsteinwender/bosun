import Foundation

/// Finds repos with a backlog in project folders.
///
/// Searches up to depth 3 for folders named `backlog` that contain at least one Markdown file
/// with `id:` in its frontmatter, or a `board.yml`. Also `docs/tickets` with a `board.yml`.
/// Only folder names and the beginning of these files are read.
nonisolated enum ProjectDiscovery {
    struct Found: Equatable, Sendable {
        /// Path of the backlog folder, like `Project.path`.
        let backlogPath: String
        /// Project folder in which it was found.
        let root: String
    }

    /// `root/repo/backlog` is depth 2, `root/repo/docs/backlog` and `root/repo/docs/tickets` depth 3.
    static let maxDepth = 3
    /// Folders the search doesn't look into.
    static let skippedNames: Set<String> = ["node_modules", "build", "DerivedData", "Pods", "_archiv", "_Archiv"]

    static func find(in roots: [String]) -> [Found] {
        roots.flatMap { root in
            let url = URL(filePath: root, directoryHint: .isDirectory)
            var found: [Found] = []
            visit(url, depth: 1, root: root, into: &found)
            return found
        }
    }

    @concurrent
    static func findInBackground(in roots: [String]) async -> [Found] {
        find(in: roots)
    }

    private static func visit(_ folder: URL, depth: Int, root: String, into found: inout [Found]) {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles]
        )) ?? []
        for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            guard values?.isDirectory == true, values?.isPackage != true else { continue }
            let name = child.lastPathComponent
            if name == "backlog" {
                if containsTickets(child) {
                    found.append(Found(backlogPath: child.standardizedFileURL.path(percentEncoded: false), root: root))
                }
            } else if isTicketsFolder(child) {
                found.append(Found(backlogPath: child.standardizedFileURL.path(percentEncoded: false), root: root))
            } else if depth < maxDepth, !skippedNames.contains(name), !name.hasSuffix(".noindex") {
                visit(child, depth: depth + 1, root: root, into: &found)
            }
        }
    }

    /// At least one `.md` file (other than README) starts with frontmatter that contains `id:`.
    /// Or there is a `board.yml`: then it is a freshly set up, still empty backlog.
    static func containsTickets(_ backlog: URL) -> Bool {
        if hasBoardFile(backlog) { return true }
        let files = (try? FileManager.default.contentsOfDirectory(at: backlog, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return files.contains { file in
            guard file.pathExtension == "md", file.lastPathComponent != "README.md",
                  let handle = try? FileHandle(forReadingFrom: file) else { return false }
            defer { try? handle.close() }
            let head = String(decoding: (try? handle.read(upToCount: 2048)) ?? Data(), as: UTF8.self)
            guard head.hasPrefix("---") else { return false }
            let frontmatter = head.dropFirst(3).components(separatedBy: "\n---").first ?? ""
            return frontmatter.components(separatedBy: "\n").contains { $0.hasPrefix("id:") }
        }
    }

    /// `docs/tickets` with a `board.yml`. Without a `board.yml` it is just some folder
    /// named `tickets`, which Bosun doesn't consider a backlog.
    static func isTicketsFolder(_ folder: URL) -> Bool {
        let url = folder.standardizedFileURL
        return url.lastPathComponent == "tickets" && url.deletingLastPathComponent().lastPathComponent == "docs" && hasBoardFile(url)
    }

    static func hasBoardFile(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: "board.yml").path(percentEncoded: false))
    }
}
