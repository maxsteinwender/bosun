import Foundation

/// The contents of the "New Ticket" dialog. ID, file name and frontmatter are built from it.
nonisolated struct NewTicketDraft: Equatable, Sendable {
    var prefix = ""
    var title = ""
    var slug = ""
    var status = "open"
    var severity: Severity = .medium
    /// In which language the severity is written to the file.
    var severityWording = Severity.Wording.app
    var mode = "plan-first"
    var target = ""
    var source = ""
    /// IDs without a prefix, just consecutive numbers like `001`. `prefix` is empty then.
    var unprefixed = false
    /// Fields from the repo's template that Bosun doesn't know, e.g. `owner`, `reviewer`.
    var otherFields: [String: String] = [:]

    /// What is still missing before the ticket can be created. Empty means all good.
    var problems: [String] {
        var problems: [String] = []
        if !unprefixed, !Self.isValidPrefix(prefix) { problems.append(String(localized: "Prefix: 1–6 uppercase letters (A–Z)")) }
        if title.trimmingCharacters(in: .whitespaces).isEmpty { problems.append(String(localized: "Title is missing")) }
        if Self.slug(from: slug).isEmpty { problems.append(String(localized: "Slug is missing")) }
        return problems
    }

    static func isValidPrefix(_ prefix: String) -> Bool {
        (1...6).contains(prefix.count) && prefix.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    /// An ID without a prefix: digits only, e.g. "001".
    static func isUnprefixedID(_ id: String) -> Bool {
        !id.isEmpty && id.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// File name for the assigned ID, e.g. "APP-64-faq-joint-borrowers.md" or "003-avatar-rollout.md".
    func fileName(id: String) -> String {
        "\(id)-\(Self.slug(from: slug)).md"
    }

    /// Next free ID for the prefix. All known IDs count (backlog, done, trash).
    /// The digit count follows the existing IDs, two digits if there are none ("APP-63" → "APP-64", new → "XY-01").
    /// Empty prefix means digit-only IDs, at least three digits ("002" → "003", new → "001").
    static func nextID(prefix: String, existing: some Sequence<String>) -> String {
        var highest = 0
        var width = prefix.isEmpty ? 3 : 2
        for id in existing {
            let digits: Substring
            if prefix.isEmpty {
                guard isUnprefixedID(id) else { continue }
                digits = Substring(id)
            } else {
                guard id.hasPrefix(prefix + "-") else { continue }
                digits = id.dropFirst(prefix.count + 1).prefix { $0.isNumber }
            }
            guard !digits.isEmpty, let number = Int(digits) else { continue }
            highest = max(highest, number)
            width = max(width, digits.count)
        }
        let number = String(highest + 1)
        let padded = String(repeating: "0", count: max(0, width - number.count)) + number
        return prefix.isEmpty ? padded : "\(prefix)-\(padded)"
    }

    /// Short file name part from a title: umlauts spelled out, only a–z and 0–9, at most 5 words.
    static func slug(from text: String) -> String {
        let replaced = text.lowercased()
            .replacingOccurrences(of: "ä", with: "ae")
            .replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue")
            .replacingOccurrences(of: "ß", with: "ss")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
        let words = replaced
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
            .prefix(5)
        return words.joined(separator: "-")
    }

    /// IDs from file names like "APP-44-faq.md" or "001-faq.md" (for files whose frontmatter Bosun couldn't read).
    static func ids(fromFileNames names: some Sequence<String>) -> [String] {
        names.compactMap { TicketParser.ticketID(fromFileName: $0) }
    }
}
