import Foundation

/// A ticket as it is written in a Markdown file.
/// Bosun only reads it. The `body` is never written back.
nonisolated struct Ticket: Identifiable, Hashable, Sendable {
    /// The ticket ID from the frontmatter, e.g. "APP-60".
    var ticketID: String
    var title: String
    /// Raw status value. `BoardSchema` decides which column it gets.
    var status: String
    var mode: String?
    var severity: Severity?
    /// The severity as written in the file (`hoch` or `high`), for writing back and undoing.
    var severityValue: String? = nil
    var target: String?
    var source: String?
    var blockedBy: [String]
    var body: String

    let fileURL: URL
    let isInDoneFolder: Bool
    let fingerprint: FileFingerprint
    /// Set if the frontmatter was not valid YAML and the line-based fallback had to step in.
    var parseWarning: String?
    /// When the ticket was done. Only set for done tickets, see `DoneDates`.
    var doneDate: Date? = nil
    /// `true` if `doneDate` comes from the Git history, `false` if it is the file's modification date.
    var doneDateFromGit = false
    /// Is in the trash folder.
    var isInTrash = false
    /// Set if the frontmatter is invalid only because of missing quotes and Bosun can repair it.
    var repair: FrontmatterRepair? = nil
    /// Simple header lines Bosun doesn't know, e.g. `owner: Alex`. Only used as suggestions in the "New Ticket" dialog.
    var otherFields: [String: String] = [:]

    /// For SwiftUI lists: the file path is always unique, the ticket ID not necessarily
    /// (two files with the same ID would be a mistake in the repo, but both should still be shown).
    var id: URL { fileURL }

    var isPlanFirst: Bool { mode == "plan-first" }
}
