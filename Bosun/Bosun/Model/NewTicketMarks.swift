import Foundation

/// Remembers per project which tickets pulled from the remote have not been opened yet.
/// Only on this Mac, like the column customizations (`ColumnCustomization`). Key: path of the backlog.
nonisolated enum NewTicketMarks {
    static let storageKey = "newFromRemote"

    static func load(for key: String, defaults: UserDefaults = .standard) -> Set<String> {
        Set(all(defaults)[key] ?? [])
    }

    static func save(_ fileNames: Set<String>, for key: String, defaults: UserDefaults = .standard) {
        var marks = all(defaults)
        marks[key] = fileNames.isEmpty ? nil : fileNames.sorted()
        if let data = try? JSONEncoder().encode(marks) { defaults.set(data, forKey: storageKey) }
    }

    private static func all(_ defaults: UserDefaults) -> [String: [String]] {
        guard let data = defaults.data(forKey: storageKey) else { return [:] }
        return (try? JSONDecoder().decode([String: [String]].self, from: data)) ?? [:]
    }
}
