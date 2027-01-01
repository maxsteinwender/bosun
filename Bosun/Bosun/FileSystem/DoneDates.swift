import Foundation
import Synchronization

/// Reads when tickets were moved into the done folder.
///
/// The tickets have no date field. The date is in the Git history, though: in the commit that
/// created the file in `done/` or moved it there. A single `git log` call returns this
/// for all files at once.
nonisolated enum DoneDates {
    /// What was read last, per folder. In a long history the full log takes a while, and every
    /// change to a ticket loads the board again. So only the new commits are read. Lives only in memory.
    private struct Known {
        let head: String
        let dates: [String: Date]
    }
    private static let known = Mutex<[URL: Known]>([:])

    /// File name → date of the last commit that brought the file into `doneFolder`.
    /// Empty if the folder is not inside a Git repo.
    static func fromGit(doneFolder: URL) -> [String: Date] {
        // Outside a repo git fails, in which case there simply is no Git data.
        guard let head = try? GitClient.run(["rev-parse", "HEAD"], in: doneFolder).trimmingCharacters(in: .whitespacesAndNewlines) else { return [:] }
        let before = known.withLock { $0[doneFolder] }
        if let before, before.head == head { return before.dates }

        // After a rebase or a branch switch the old state is not part of the history any more: read everything again.
        let continues = before.map { (try? GitClient.run(["merge-base", "--is-ancestor", $0.head, head], in: doneFolder)) != nil } ?? false
        let range = continues ? "\(before?.head ?? "")..\(head)" : head
        guard let output = try? GitClient.run(
            ["-c", "core.quotePath=false", "log", "--diff-filter=AR", "-M", "--name-only", "--format=@%aI", range, "--", "."],
            in: doneFolder, timeout: 120
        ) else { return [:] }
        let dates = (continues ? before?.dates ?? [:] : [:]).merging(parse(output)) { _, new in new }
        known.withLock { $0[doneFolder] = Known(head: head, dates: dates) }
        return dates
    }

    /// Evaluates the output of `git log --name-only --format=@<date>`.
    /// The log is newest first, the first hit per file wins.
    static func parse(_ output: String) -> [String: Date] {
        var dates: [String: Date] = [:]
        var current: Date?
        for line in output.components(separatedBy: "\n") {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("@") {
                current = try? Date(String(line.dropFirst()), strategy: .iso8601)
            } else if !line.isEmpty, let current {
                let name = (line as NSString).lastPathComponent
                if dates[name] == nil {
                    dates[name] = current
                }
            }
        }
        return dates
    }

    /// Sets `doneDate` for all done tickets: from Git, otherwise the file's modification date.
    static func apply(to tickets: inout [Ticket], doneFolder: URL, doneStatus: String) {
        let needsDate = tickets.indices.filter { tickets[$0].isInDoneFolder || tickets[$0].status == doneStatus }
        guard !needsDate.isEmpty else { return }

        let gitDates = fromGit(doneFolder: doneFolder)
        for index in needsDate {
            if tickets[index].isInDoneFolder, let date = gitDates[tickets[index].fileURL.lastPathComponent] {
                tickets[index].doneDate = date
                tickets[index].doneDateFromGit = true
            } else {
                tickets[index].doneDate = tickets[index].fingerprint.modificationDate
                tickets[index].doneDateFromGit = false
            }
        }
    }
}
