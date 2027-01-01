import Foundation

/// Urgency of a ticket, `severity:` in the frontmatter. This is the "priority".
///
/// Files may use German or English values (`hoch` or `high`). When writing, Bosun sticks to the
/// language the repo already uses, see `Wording`.
nonisolated enum Severity: String, CaseIterable, Sendable {
    case blocker, high, medium, low, idea

    /// Language of the severity values in the ticket files.
    enum Wording: Sendable {
        case german, english

        /// For a repo without severity values: the language Bosun is running in.
        static var app: Wording { AppLanguage.current == .german ? .german : .english }

        /// The language that dominates the values. `nil` if neither clearly does (`blocker` is the same in both).
        static func prevailing(in values: some Sequence<String>) -> Wording? {
            var german = 0, english = 0
            for value in values {
                switch Wording(value) {
                case .german: german += 1
                case .english: english += 1
                case nil: break
                }
            }
            if german == english { return nil }
            return german > english ? .german : .english
        }

        /// Language of a single value, `nil` for `blocker` and unknown values.
        init?(_ fileValue: String) {
            guard let severity = Severity(fileValue: fileValue), severity != .blocker else { return nil }
            self = severity.rawValue == fileValue.lowercased() ? .english : .german
        }
    }

    /// Reads the value from the frontmatter, ignoring case.
    init?(fileValue: String) {
        let value = fileValue.lowercased()
        guard let match = Self.allCases.first(where: { $0.rawValue == value || $0.germanValue == value }) else { return nil }
        self = match
    }

    /// How the severity is written in the file.
    func fileValue(_ wording: Wording) -> String {
        wording == .german ? germanValue : rawValue
    }

    private var germanValue: String {
        switch self {
        case .blocker: "blocker"
        case .high: "hoch"
        case .medium: "mittel"
        case .low: "niedrig"
        case .idea: "idee"
        }
    }

    /// Sort key: smaller = more urgent.
    var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// Text for the UI.
    var label: String {
        switch self {
        case .blocker: "Blocker"
        case .high: String(localized: "High")
        case .medium: String(localized: "Medium")
        case .low: String(localized: "Low")
        case .idea: String(localized: "Idea")
        }
    }
}
