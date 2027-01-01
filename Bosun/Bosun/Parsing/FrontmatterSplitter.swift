import Foundation

/// Splits a Markdown file into frontmatter (between the first two `---` lines) and body.
nonisolated enum FrontmatterSplitter {
    nonisolated struct Parts: Equatable, Sendable {
        let frontmatter: String
        let body: String
    }

    /// `nil` if the file doesn't start with a complete `---` block.
    static func split(_ text: String) -> Parts? {
        var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasPrefix("\u{FEFF}") {
            normalized.removeFirst()
        }

        let lines = normalized.components(separatedBy: "\n")
        guard isFence(lines.first) else { return nil }
        guard let end = lines.indices.dropFirst().first(where: { isFence(lines[$0]) }) else { return nil }

        var bodyLines = lines[(end + 1)...]
        while bodyLines.first?.isEmpty == true {
            bodyLines = bodyLines.dropFirst()
        }

        return Parts(
            frontmatter: lines[1..<end].joined(separator: "\n"),
            body: bodyLines.joined(separator: "\n")
        )
    }

    private static func isFence(_ line: String?) -> Bool {
        line?.trimmingCharacters(in: .whitespaces) == "---"
    }
}
