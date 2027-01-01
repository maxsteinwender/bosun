import Foundation

/// The language Bosun is running in: German or English. macOS picks it from the system settings.
/// Matters for everything Bosun writes into a repo that is not in the String Catalog, such as dates and severities.
nonisolated enum AppLanguage: String, Sendable {
    case german = "de"
    case english = "en"

    static var current: AppLanguage {
        Bundle.main.preferredLocalizations.first?.hasPrefix("de") == true ? .german : .english
    }

    /// Date for ticket files: `31.12.2026` in German, `2026-12-31` in English.
    func fileDate(_ date: Date) -> String {
        switch self {
        case .german:
            date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "de_DE")))
        case .english:
            date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        }
    }
}
