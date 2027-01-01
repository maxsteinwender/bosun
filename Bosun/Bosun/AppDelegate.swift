import AppKit
import UserNotifications

/// The classic macOS app delegate. Bosun needs it for clicks on notifications.
/// It also owns the project list, so that windows, menu bar and notifications see the same one.
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// When testing, Xcode launches Bosun as the host for the tests. The project list then stays empty:
    /// the real projects live under ~/Documents, and every new test build would otherwise trigger the privacy prompt.
    ///
    /// The same goes for Xcode previews: the whole app launches in the background there too, and syncing could pull
    /// tickets into real repos. Previews only show their own sample data.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

    let projects = isRunningTests ? ProjectList(projects: [], stores: [:], selectedPath: nil) : ProjectList()
    /// Toggle in the settings: icon in the menu bar.
    static let menuBarKey = "showMenuBarExtra"
    private let notifier = ReviewNotifier()
    /// Opens the main window if it is closed. Set by a view that has access to `openWindow`.
    var openBoardWindow: () -> Void = {}

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        // Failed push: notice in the affected project.
        PushQueue.shared.onFailure = { [weak self] root, reason in
            self?.projects.pushFailed(root: root, reason: reason)
        }
        // Rejected because the remote is ahead: fetch its state, after that Bosun pushes on its own.
        PushQueue.shared.onRejected = { [weak self] root in
            self?.projects.pushRejected(root: root)
        }
        // Projects load here and not in the window: menu bar and notifications need them even without a window.
        guard !Self.isRunningTests else { return }
        AppUpdater.shared.start()
        Task {
            await projects.openAll()
            await projects.discover()
        }
        // What is Claude working on right now? Check the transcripts every few seconds.
        Task { [projects] in
            while !Task.isCancelled {
                let enabled = UserDefaults.standard.object(forKey: ClaudeActivity.storageKey) as? Bool ?? true
                await projects.refreshClaudeActivity(enabled: enabled)
                // In the background less often is enough: at most the menu bar icon is visible there.
                try? await Task.sleep(for: NSApp.isActive ? ClaudeActivity.refreshInterval : ClaudeActivity.backgroundRefreshInterval)
            }
        }
        // Check every 5 minutes whether there are new tickets on the remote.
        Task { [projects] in
            while !Task.isCancelled {
                try? await Task.sleep(for: BoardStore.backgroundSyncInterval)
                await projects.syncAllWithRemote(.background)
            }
        }
        projects.onExternalChanges = { [weak self] changes in
            guard let self else { return }
            notifier.handle(changes) { self.projects.project(atPath: $0)?.name ?? "" }
        }
    }

    /// When Bosun comes to the front, look for new repos in the project folders (at most every 30 s)
    /// and sync with the remotes (at most once a minute).
    func applicationDidBecomeActive(_ notification: Notification) {
        guard !Self.isRunningTests else { return }
        PushQueue.shared.retryFailedNow()
        Task { await projects.discoverIfStale() }
        Task { await projects.syncAllWithRemote(.activation) }
    }

    /// With a menu bar icon Bosun keeps running without a window, without it closing the window quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: Self.menuBarKey) as? Bool ?? true)
    }

    /// Pending pushes on quit: try for up to 5 s, otherwise the commits stay local and go out on the next launch.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard PushQueue.shared.hasPending else { return .terminateNow }
        Task {
            await PushQueue.shared.flushAll(timeout: .seconds(5))
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Click on the Dock icon while no window is open: reopen the board.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { openBoardWindow() }
        return true
    }

    /// Click on a notification: bring Bosun to the front, select project and card.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let projectPath = info["projectPath"] as? String
        let fileName = info["fileName"] as? String
        await MainActor.run {
            showCard(projectPath: projectPath, fileName: fileName)
        }
    }

    /// If a notification arrives while Bosun is frontmost, it is shown anyway.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func showCard(projectPath: String?, fileName: String?) {
        openBoardWindow()
        NSApp.activate()
        if let projectPath, let fileName {
            projects.reveal(projectPath: projectPath, fileName: fileName)
        }
    }
}
