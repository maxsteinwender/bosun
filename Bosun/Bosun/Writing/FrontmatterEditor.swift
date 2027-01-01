import Foundation

/// Changes exactly one line in the frontmatter and leaves everything else byte for byte:
/// other fields, order, comments, line endings and the whole body.
nonisolated enum FrontmatterEditor {
    enum EditError: Error, Equatable {
        case noFrontmatter
    }

    /// Sets `key: value` and keeps a comment behind the value. If the field does not exist, it is added before the
    /// closing `---`. If it is there more than once, the last one counts, as in `FallbackFrontmatterParser`.
    static func setField(_ key: String, to value: String, in text: String) throws -> String {
        // Split lines at "\n". A "\r" (Windows line ending) stays at the end of the line and is thus preserved.
        var lines = text.components(separatedBy: "\n")
        guard let first = lines.first, isFence(first) else { throw EditError.noFrontmatter }
        guard let end = lines.indices.dropFirst().first(where: { isFence(lines[$0]) }) else {
            throw EditError.noFrontmatter
        }

        let newLine = "\(key): \(quoteIfNeeded(value))"
        if let index = (1..<end).last(where: { lineHasKey(lines[$0], key) }) {
            let old = lines[index].drop { $0 != ":" }.dropFirst()
            lines[index] = newLine + splitComment(String(old)).comment + (lines[index].hasSuffix("\r") ? "\r" : "")
        } else {
            lines.insert(newLine + (lines[end].hasSuffix("\r") ? "\r" : ""), at: end)
        }
        return lines.joined(separator: "\n")
    }

    /// Splits what follows `key:` into the value and a comment (`open  # or done`), including the spaces before it.
    ///
    /// If YAML can't read the value because of a colon, it was never meant as YAML. Then the whole line is the value.
    static func splitComment(_ text: String) -> (value: String, comment: String) {
        let whole = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var quote: Character?
        var previous: Character = " "
        for index in whole.indices {
            let character = whole[index]
            if let open = quote {
                if character == open, previous != "\\" || open == "'" { quote = nil }
            } else if index == whole.startIndex, character == "\"" || character == "'" {
                quote = character
            } else if character == "#", previous.isWhitespace {
                let value = whole[..<index].trimmingCharacters(in: .whitespaces)
                if hasStrayColon(value) { break }
                let comment = whole[whole.index(whole.startIndex, offsetBy: value.count)...]
                return (value, value.isEmpty ? " " + comment : String(comment))
            }
            previous = character
        }
        return (whole, "")
    }

    /// A colon that ends the value or is followed by a space: YAML takes it for another field.
    static func hasStrayColon(_ value: String) -> Bool {
        guard let first = value.first, !"\"'[{|>".contains(first) else { return false }
        return value.contains(": ") || value.hasSuffix(":")
    }

    /// Quotes a value if YAML would otherwise misread it.
    static func quoteIfNeeded(_ value: String) -> String {
        guard needsQuotes(value) else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func needsQuotes(_ value: String) -> Bool {
        if value.isEmpty { return true }
        if value != value.trimmingCharacters(in: .whitespaces) { return true }
        if value.contains(": ") || value.hasSuffix(":") || value.contains(" #") { return true }
        if let first = value.first, "-?:,[]{}#&*!|>'\"%@`".contains(first) { return true }
        // Words YAML would read as a boolean, null or number.
        let lowered = value.lowercased()
        if ["true", "false", "yes", "no", "on", "off", "null", "~"].contains(lowered) { return true }
        if Double(value) != nil { return true }
        return false
    }

    private static func isFence(_ line: String) -> Bool {
        var line = line
        if line.hasPrefix("\u{FEFF}") { line.removeFirst() }
        return line.trimmingCharacters(in: .whitespacesAndNewlines) == "---"
    }

    /// Only fields at the far left count, indented lines belong to lists or blocks.
    private static func lineHasKey(_ line: String, _ key: String) -> Bool {
        guard line.hasPrefix(key) else { return false }
        let rest = line.dropFirst(key.count).drop { $0 == " " || $0 == "\t" }
        return rest.first == ":"
    }
}
