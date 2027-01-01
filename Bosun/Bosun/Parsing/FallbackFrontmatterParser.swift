import Foundation

/// Fallback for frontmatter that isn't valid YAML.
/// Reads flat `key: value` lines and splits at the first colon. This way
/// `title: Footer: Social-Media-Icons` is still read correctly.
nonisolated enum FallbackFrontmatterParser {
    static func parse(_ frontmatter: String) -> RawFrontmatter {
        var values: [String: String] = [:]

        for line in frontmatter.components(separatedBy: "\n") {
            // Indented lines, list items and comments are not flat fields.
            guard let first = line.first, !first.isWhitespace, first != "#", first != "-" else { continue }
            guard let colon = line.firstIndex(of: ":") else { continue }

            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let value = FrontmatterEditor.splitComment(String(line[line.index(after: colon)...])).value
            if !value.isEmpty {
                values[key] = value
            }
        }

        return RawFrontmatter(
            id: values["id"].map(unquote),
            title: values["title"].map(unquote),
            status: values["status"].map(unquote),
            mode: values["mode"].map(unquote),
            severity: values["severity"].map(unquote),
            target: values["target"].map(unquote),
            source: values["source"].map(unquote),
            blockedBy: values["blocked_by"].map(list) ?? []
        )
    }

    /// Removes matching outer quotes: `"Text"` or `'Text'` → `Text`.
    static func unquote(_ value: String) -> String {
        guard value.count >= 2, let first = value.first, first == "\"" || first == "'", value.last == first else {
            return value
        }
        return String(value.dropFirst().dropLast())
    }

    /// `[A, B]` → `["A", "B"]`, `[]` → `[]`, `A` → `["A"]`.
    static func list(_ value: String) -> [String] {
        guard value.hasPrefix("["), value.hasSuffix("]") else { return [unquote(value)] }
        return value.dropFirst().dropLast()
            .split(separator: ",")
            .map { unquote($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
    }
}
