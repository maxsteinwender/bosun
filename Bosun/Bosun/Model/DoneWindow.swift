import Foundation

/// Which done tickets the Done column shows.
nonisolated enum DoneWindow: String, CaseIterable, Identifiable, Sendable {
    case week
    case month
    case all

    var id: Self { self }

    /// Key in the app settings.
    static let storageKey = "doneWindow"

    var label: String {
        switch self {
        case .week: String(localized: "Last 7 days")
        case .month: String(localized: "Last 30 days")
        case .all: String(localized: "All")
        }
    }

    /// Short form for the column header.
    var shortLabel: String {
        switch self {
        case .week: String(localized: "7 days")
        case .month: String(localized: "30 days")
        case .all: String(localized: "All")
        }
    }

    private var days: Int? {
        switch self {
        case .week: 7
        case .month: 30
        case .all: nil
        }
    }

    /// Does a ticket with this date fall into the time window? Without a date it is shown,
    /// so that nothing disappears unnoticed.
    func includes(_ date: Date?, now: Date = .now) -> Bool {
        guard let days, let date else { return true }
        return date >= now.addingTimeInterval(-Double(days) * 24 * 60 * 60)
    }
}
