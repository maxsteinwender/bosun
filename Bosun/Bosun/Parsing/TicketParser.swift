import Foundation
import Yams

/// Turns the text of a ticket file into a `Ticket` or, if that fails, into a `LoadIssue`.
nonisolated enum TicketParser {
    enum Outcome: Equatable, Sendable {
        case ticket(Ticket)
        case issue(LoadIssue)
    }

    static let fallbackWarning = String(localized: """
        The frontmatter is not valid YAML, Bosun read it line by line. \
        Common cause: a colon followed by a space in an unquoted value.
        """)

    static func parse(text: String, fileURL: URL, isInDoneFolder: Bool, fingerprint: FileFingerprint) -> Outcome {
        guard let parts = FrontmatterSplitter.split(text) else {
            return .issue(LoadIssue(
                fileURL: fileURL,
                message: String(localized: "No frontmatter found: the file does not start with a --- block.")
            ))
        }

        let raw: RawFrontmatter
        var warning: String?
        var repair: FrontmatterRepair?
        do {
            raw = try YAMLDecoder().decode(RawFrontmatter.self, from: parts.frontmatter)
        } catch {
            raw = FallbackFrontmatterParser.parse(parts.frontmatter)
            warning = fallbackWarning
            repair = FrontmatterRepair.diagnose(frontmatter: parts.frontmatter)
        }

        let fileName = fileURL.deletingPathExtension().lastPathComponent
        let ticket = Ticket(
            ticketID: nonEmpty(raw.id) ?? ticketID(fromFileName: fileName) ?? fileName,
            title: nonEmpty(raw.title) ?? fileName,
            status: nonEmpty(raw.status) ?? "",
            mode: nonEmpty(raw.mode),
            severity: nonEmpty(raw.severity).flatMap { Severity(fileValue: $0) },
            severityValue: nonEmpty(raw.severity),
            target: nonEmpty(raw.target),
            source: nonEmpty(raw.source),
            blockedBy: raw.blockedBy,
            body: parts.body,
            fileURL: fileURL,
            isInDoneFolder: isInDoneFolder,
            fingerprint: fingerprint,
            parseWarning: warning,
            repair: repair,
            otherFields: otherFields(in: parts.frontmatter)
        )
        return .ticket(ticket)
    }

    /// "APP-60-retrocessions-landingpage" → "APP-60", "001-avatar-rollout" → "001"
    static func ticketID(fromFileName fileName: String) -> String? {
        if let match = fileName.firstMatch(of: /^[A-Za-z]+-\d+/) { return String(match.output) }
        if let match = fileName.firstMatch(of: /^(\d+)-/) { return String(match.output.1) }
        return nil
    }

    /// Header lines `key: value` without indentation whose key Bosun doesn't know. Lists and blocks don't count.
    static func otherFields(in frontmatter: String) -> [String: String] {
        var fields: [String: String] = [:]
        for rawLine in frontmatter.components(separatedBy: "\n") {
            let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
            guard let first = line.first, first.isLetter, let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon])
            guard !key.contains(" "), !TicketTemplate.knownFieldNames.contains(key) else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty, let start = value.first, !"[{|>&*".contains(start) else { continue }
            fields[key] = FallbackFrontmatterParser.unquote(value)
        }
        return fields
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespaces), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
