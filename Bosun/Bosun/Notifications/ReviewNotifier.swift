import AppKit
import OSLog
import UserNotifications

/// Sends a macOS notification when a ticket is moved to Review from outside.
/// If Bosun is in front, the banner in the window is enough and no notification is sent.
final class ReviewNotifier {
    /// Switch in the settings.
    static let storageKey = "notifyOnReview"
    nonisolated static let reviewStatus = "review"

    /// What the notification says and where a click leads.
    nonisolated struct Message: Equatable, Sendable {
        let title: String
        let subtitle: String
        let body: String
        let projectPath: String
        let fileName: String
    }

    private let defaults: UserDefaults
    private var hasAskedForPermission = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func handle(_ changes: [StatusChange], projectName: (String) -> String) {
        guard defaults.object(forKey: Self.storageKey) as? Bool ?? true, !NSApp.isActive else { return }
        guard let message = Self.message(for: changes, projectName: projectName) else { return }
        Task { await post(message) }
    }

    /// Combines all moves to Review into one notification, or `nil` if there are none.
    nonisolated static func message(for changes: [StatusChange], projectName: (String) -> String) -> Message? {
        let reviews = changes.filter { $0.to == reviewStatus }
        guard let first = reviews.first else { return nil }
        let names = Set(reviews.map { projectName($0.projectPath) }).sorted()
        if reviews.count == 1 {
            return Message(
                title: String(localized: "\(first.ticketID) is ready for review"),
                subtitle: names.joined(),
                body: first.title,
                projectPath: first.projectPath,
                fileName: first.fileName
            )
        }
        return Message(
            title: String(localized: "\(reviews.count) tickets are ready for review"),
            subtitle: names.joined(separator: ", "),
            body: reviews.map(\.ticketID).joined(separator: ", "),
            projectPath: first.projectPath,
            fileName: first.fileName
        )
    }

    private func post(_ message: Message) async {
        let center = UNUserNotificationCenter.current()
        if !hasAskedForPermission {
            hasAskedForPermission = true
            // Only really asks the very first time, after that macOS remembers the answer.
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.subtitle = message.subtitle
        content.body = message.body
        content.userInfo = ["projectPath": message.projectPath, "fileName": message.fileName]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await center.add(request)
        } catch {
            Self.log.error("Notification not sent: \(error.localizedDescription, privacy: .public)")
        }
    }

    static let log = Logger(subsystem: "com.maxsteinwender.Bosun", category: "ReviewNotifier")
}
