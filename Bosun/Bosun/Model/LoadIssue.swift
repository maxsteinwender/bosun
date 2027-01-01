import Foundation

/// A file Bosun could not turn into a ticket, e.g. because the frontmatter is missing.
nonisolated struct LoadIssue: Identifiable, Hashable, Sendable {
    let fileURL: URL
    let message: String

    var id: URL { fileURL }
}
