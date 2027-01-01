import Foundation
import Yams

/// Finds frontmatter lines that YAML can't read only because quotes are missing.
///
/// It recognizes the cases that can be explained in one sentence: a colon followed by a space in the value
/// or a colon at the end. The frontmatter is only repairable if quoting these fields
/// actually turns it into valid YAML. `diagnose` checks that in memory before offering anything.
nonisolated struct FrontmatterRepair: Hashable, Sendable {
    nonisolated struct Field: Hashable, Sendable {
        let key: String
        /// The value as written in the file. Bosun writes it unchanged, just in quotes.
        let value: String
        /// The whole line, for display.
        let line: String
        let reason: String
    }

    let fields: [Field]

    static func diagnose(frontmatter: String) -> FrontmatterRepair? {
        var fields: [Field] = []
        var lines = frontmatter.components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            guard let match = line.firstMatch(of: /^([A-Za-z_][A-Za-z0-9_-]*):[ \t]+(.+?)\s*$/) else { continue }
            let key = String(match.1)
            let value = FrontmatterEditor.splitComment(String(match.2)).value
            guard let reason = problem(in: value) else { continue }
            fields.append(Field(key: key, value: value, line: line, reason: reason))
            lines[index] = "\(key): \(FrontmatterEditor.quoteIfNeeded(value))"
        }
        guard !fields.isEmpty,
              (try? YAMLDecoder().decode(RawFrontmatter.self, from: lines.joined(separator: "\n"))) != nil else { return nil }
        return FrontmatterRepair(fields: fields)
    }

    /// Why YAML can't read this value without quotes. `nil` if it is fine as it is
    /// or already structured (quotes, list, block).
    static func problem(in value: String) -> String? {
        guard FrontmatterEditor.hasStrayColon(value) else { return nil }
        return value.contains(": ") ? String(localized: "colon followed by a space in the value") : String(localized: "colon at the end of the value")
    }
}
