import Foundation

/// The frontmatter fields as written in the file. Everything is optional:
/// a missing field shouldn't make a ticket invisible.
nonisolated struct RawFrontmatter: Decodable, Equatable, Sendable {
    var id: String?
    var title: String?
    var status: String?
    var mode: String?
    var severity: String?
    var target: String?
    var source: String?
    var blockedBy: [String] = []

    enum CodingKeys: String, CodingKey {
        case id, title, status, mode, severity, target, source
        case blockedBy = "blocked_by"
    }

    init(
        id: String? = nil, title: String? = nil, status: String? = nil, mode: String? = nil,
        severity: String? = nil, target: String? = nil, source: String? = nil, blockedBy: [String] = []
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.mode = mode
        self.severity = severity
        self.target = target
        self.source = source
        self.blockedBy = blockedBy
    }

    /// Lenient reading: numbers become text, a single value for `blocked_by` becomes a list.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func text(_ key: CodingKeys) -> String? {
            if let value = try? container.decodeIfPresent(String.self, forKey: key) { return value }
            if let value = try? container.decodeIfPresent(Int.self, forKey: key) { return String(value) }
            if let value = try? container.decodeIfPresent(Double.self, forKey: key) { return String(value) }
            return nil
        }

        id = text(.id)
        title = text(.title)
        status = text(.status)
        mode = text(.mode)
        severity = text(.severity)
        target = text(.target)
        source = text(.source)

        if let list = try? container.decodeIfPresent([String].self, forKey: .blockedBy) {
            blockedBy = list
        } else if let single = text(.blockedBy) {
            blockedBy = [single]
        }
    }
}
