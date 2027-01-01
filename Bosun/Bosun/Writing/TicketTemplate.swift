import Foundation

/// Layout of a new ticket, read from the backlog's README.
///
/// The README shows the format as a ```markdown block with frontmatter. From it Bosun takes the
/// order of the fields and the `##` sections. Section contents stay empty, only placeholders
/// like `_(empty, …)_` are copied, so the ticket looks like one Claude creates.
///
/// The template is applied exactly: a new ticket gets only its fields. Fields Bosun does not know
/// (e.g. `owner`, `reviewer`) are carried over with the template's value as the default.
/// A heading like `# {id}: {title}` below the frontmatter is filled with ID and title.
nonisolated struct TicketTemplate: Equatable, Sendable {
    struct Section: Equatable, Sendable {
        let heading: String
        /// Italic placeholder from the template, e.g. `_(empty)_`.
        let placeholder: String?
        /// The template calls the section "Optional" (e.g. "Decision needed"). New tickets leave it out:
        /// an empty "Decision needed" section would look like an open question.
        var isOptional = false
    }

    var fieldOrder: [String]
    var sections: [Section]
    /// Values from the template's frontmatter. They only count for fields Bosun does not know (`otherFieldNames`):
    /// for `severity` or `target` they are examples, not defaults.
    var fieldValues: [String: String] = [:]
    /// Heading above the first section, with `{id}` and `{title}` as placeholders.
    var heading: String? = nil
    /// Fields that are lists in the template (`repos: []`). Input like `workspace, deck` becomes `[workspace, deck]`.
    var listFieldNames: Set<String> = []

    /// Fields Bosun knows itself and asks for explicitly in the dialog.
    static let knownFieldNames: Set<String> = Set(standard.fieldOrder)

    /// Template fields Bosun does not know, in template order (e.g. `owner`, `reviewer`).
    var otherFieldNames: [String] { fieldOrder.filter { !Self.knownFieldNames.contains($0) } }

    func has(_ field: String) -> Bool { fieldOrder.contains(field) }

    /// Used when the README contains no template. Matches the template from "Set Up Backlog…".
    static let standard = TicketTemplate(
        fieldOrder: ["id", "title", "status", "mode", "severity", "target", "source", "blocked_by"],
        sections: [
            Section(heading: "Problem", placeholder: nil),
            Section(heading: String(localized: "Acceptance criteria"), placeholder: nil),
            Section(heading: String(localized: "Out of scope"), placeholder: nil),
            Section(heading: "Plan", placeholder: String(localized: "_(empty)_")),
            Section(heading: "Result", placeholder: String(localized: "_(empty)_")),
        ]
    )

    /// Reads `README.md` in the backlog folder, else `standard`.
    static func load(backlogURL: URL) -> TicketTemplate {
        guard let text = try? String(contentsOf: backlogURL.appending(path: "README.md"), encoding: .utf8) else { return .standard }
        return parse(readme: text) ?? .standard
    }

    /// Finds the first ```markdown block that starts with frontmatter.
    static func parse(readme: String) -> TicketTemplate? {
        let lines = readme.components(separatedBy: "\n")
        var index = 0
        while index < lines.count {
            defer { index += 1 }
            guard lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```markdown"),
                  index + 1 < lines.count, lines[index + 1].trimmingCharacters(in: .whitespaces) == "---" else { continue }
            let block = lines[(index + 2)...].prefix { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
            guard let end = block.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else { continue }
            var values: [String: String] = [:]
            var lists: Set<String> = []
            let fields = block[block.startIndex..<end].compactMap { line -> String? in
                guard let first = line.first, first.isLetter, let colon = line.firstIndex(of: ":") else { return nil }
                let key = String(line[..<colon])
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                // Lists like `repos: []` are not a default, just a hint at the format.
                if value.hasPrefix("[") { lists.insert(key) }
                if !value.isEmpty, !value.hasPrefix("["), !value.hasPrefix("{") {
                    values[key] = FallbackFrontmatterParser.unquote(value)
                }
                return key
            }
            let heading = block[(end + 1)...]
                .prefix { !$0.hasPrefix("## ") }
                .first { $0.hasPrefix("# ") }
            var sections: [Section] = []
            var current: String?
            var placeholder: String?
            var isOptional = false
            var sawContent = false
            func close() {
                if let current { sections.append(Section(heading: current, placeholder: placeholder, isOptional: isOptional)) }
                placeholder = nil
                isOptional = false
                sawContent = false
            }
            for line in block[(end + 1)...] {
                if line.hasPrefix("## ") {
                    close()
                    current = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                } else if current != nil {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { continue }
                    if !sawContent, trimmed.lowercased().hasPrefix("optional") { isOptional = true }
                    if placeholder == nil, trimmed.hasPrefix("_("), trimmed.hasSuffix(")_") { placeholder = trimmed }
                    sawContent = true
                }
            }
            close()
            guard fields.contains("id"), !sections.isEmpty else { continue }
            return TicketTemplate(fieldOrder: fields, sections: sections, fieldValues: values, heading: heading, listFieldNames: lists)
        }
        return nil
    }

    /// The content of the new file. Fields without a value (e.g. an empty target) are omitted.
    func render(_ draft: NewTicketDraft, id: String) -> String {
        let values: [String: String] = [
            "id": id,
            "title": draft.title.trimmingCharacters(in: .whitespaces),
            "status": draft.status,
            "mode": draft.mode,
            "severity": draft.severity.fileValue(draft.severityWording),
            "target": draft.target.trimmingCharacters(in: .whitespaces),
            "source": draft.source.trimmingCharacters(in: .whitespaces),
        ].merging(draft.otherFields.mapValues { $0.trimmingCharacters(in: .whitespaces) }) { known, _ in known }

        // Exactly the template's fields. Missing standard fields are not appended.
        var lines = ["---"]
        for key in fieldOrder {
            if key == "blocked_by" {
                lines.append("blocked_by: []")
            } else if var value = values[key], !value.isEmpty {
                // A list like `[workspace, deck]` stays a list, otherwise quote as needed.
                if listFieldNames.contains(key), !value.hasPrefix("[") { value = "[\(value)]" }
                let isList = listFieldNames.contains(key) && value.hasSuffix("]")
                lines.append("\(key): \(isList ? value : FrontmatterEditor.quoteIfNeeded(value))")
            }
        }
        lines.append("---")
        if let heading {
            lines.append("")
            lines.append(heading
                .replacingOccurrences(of: "{id}", with: id)
                .replacingOccurrences(of: "{title}", with: draft.title.trimmingCharacters(in: .whitespaces)))
        }
        for section in sections where !section.isOptional {
            lines.append("")
            lines.append("## \(section.heading)")
            if let placeholder = section.placeholder { lines.append(placeholder) }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
