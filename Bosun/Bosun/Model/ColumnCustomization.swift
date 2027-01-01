import Foundation

/// Custom column names and hidden columns per project. Purely a view setting in Bosun,
/// like the order (`ColumnOrder`): the repo, its `board.yml` and the status values in the files stay unchanged.
nonisolated struct ColumnCustomization: Codable, Equatable, Sendable {
    /// Status value → custom name.
    var titles: [String: String] = [:]
    /// Status values of the hidden columns.
    var hidden: Set<String> = []

    static let storageKey = "columnCustomizations"

    var isEmpty: Bool { titles.isEmpty && hidden.isEmpty }

    /// An empty name or the original name removes the rename. What was typed is stored
    /// (including a trailing space, otherwise "To check" couldn't be typed), but shown without surrounding whitespace.
    mutating func rename(_ status: String, to title: String, original: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        titles[status] = trimmed.isEmpty || trimmed == original ? nil : title
    }

    mutating func setHidden(_ status: String, _ isHidden: Bool) {
        if isHidden { hidden.insert(status) } else { hidden.remove(status) }
    }

    /// Lets through only the columns that are not hidden.
    func visible(_ columns: [BoardSchema.Column]) -> [BoardSchema.Column] {
        columns.filter { !hidden.contains($0.id) }
    }

    // MARK: Saving, all projects in one JSON (key: path of the backlog)

    static func decode(_ json: String) -> [String: ColumnCustomization] {
        (try? JSONDecoder().decode([String: ColumnCustomization].self, from: Data(json.utf8))) ?? [:]
    }

    static func encode(_ all: [String: ColumnCustomization]) -> String {
        let data = (try? JSONEncoder().encode(all.filter { !$0.value.isEmpty })) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    static func load(for key: String, defaults: UserDefaults = .standard) -> ColumnCustomization {
        decode(defaults.string(forKey: storageKey) ?? "{}")[key] ?? ColumnCustomization()
    }

    static func save(_ customization: ColumnCustomization, for key: String, defaults: UserDefaults = .standard) {
        var all = decode(defaults.string(forKey: storageKey) ?? "{}")
        all[key] = customization
        defaults.set(encode(all), forKey: storageKey)
    }
}

extension BoardSchema {
    /// The same schema with custom column names. Unknown statuses in `titles` are ignored.
    func renamingColumns(_ titles: [String: String]) -> BoardSchema {
        guard !titles.isEmpty else { return self }
        var copy = self
        copy.columns = columns.map { column in
            var renamed = column
            if let title = titles[column.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                renamed.title = title
            }
            return renamed
        }
        return copy
    }
}
