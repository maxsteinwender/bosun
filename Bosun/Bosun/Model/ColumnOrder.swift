import Foundation

/// Custom column order per project. Purely a view setting in Bosun,
/// the repo and its `board.yml` stay unchanged.
nonisolated enum ColumnOrder {
    /// Sorts the columns by the saved order. Columns missing from it (new in the schema)
    /// keep their place relative to the known ones; unknown entries in the list are ignored.
    static func apply(_ saved: [String], to columns: [BoardSchema.Column]) -> [BoardSchema.Column] {
        guard !saved.isEmpty else { return columns }
        let rank = Dictionary(saved.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        // Unknown columns inherit the rank of their predecessor in the schema so they don't jump to the end.
        var lastRank = -1.0
        let keyed = columns.enumerated().map { index, column -> (Double, Int, BoardSchema.Column) in
            if let known = rank[column.id] {
                lastRank = Double(known)
                return (lastRank, index, column)
            }
            return (lastRank + 0.5, index, column)
        }
        return keyed.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    /// Moves `moved` to the position of `target`: dragged to the right it lands after it, to the left before it.
    /// This way the first and last positions are reachable too.
    static func move(_ moved: String, onto target: String, in order: [String]) -> [String] {
        guard moved != target, let from = order.firstIndex(of: moved), let to = order.firstIndex(of: target) else { return order }
        var result = order
        result.remove(at: from)
        result.insert(moved, at: to)
        return result
    }

    /// Stored as JSON: project path → column IDs.
    static let storageKey = "columnOrders"

    static func decode(_ json: String) -> [String: [String]] {
        (try? JSONDecoder().decode([String: [String]].self, from: Data(json.utf8))) ?? [:]
    }

    static func encode(_ orders: [String: [String]]) -> String {
        (try? String(decoding: JSONEncoder().encode(orders), as: UTF8.self)) ?? "{}"
    }
}
