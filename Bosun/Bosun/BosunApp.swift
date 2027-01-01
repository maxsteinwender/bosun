import SwiftUI

@main
struct BosunApp: App {
    /// Connects SwiftUI to the classic app delegate, which receives clicks on notifications.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppDelegate.menuBarKey) private var showsMenuBarExtra = true

    static let boardWindowID = "board"

    var body: some Scene {
        Window("Bosun", id: Self.boardWindowID) {
            ContentView(projects: appDelegate.projects)
                // Brand blue instead of the accent color from System Settings, which macOS would otherwise prefer.
                .tint(.brand)
        }
        .defaultSize(width: 1400, height: 800)
        // The header is the macOS toolbar, without a visible title; the window can be dragged by its background.
        .windowToolbarStyle(.unified)
        .windowBackgroundDragBehavior(.enabled)
        .commands { BosunCommands(projects: appDelegate.projects) }

        // Own About window instead of the macOS one: with author, links and licenses.
        Window("About Bosun", id: AboutView.windowID) {
            AboutView()
                .tint(.brand)
                .windowMinimizeBehavior(.disabled)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .restorationBehavior(.disabled)
        .defaultPosition(.center)

        MenuBarExtra(isInserted: $showsMenuBarExtra) {
            MenuBarContent(projects: appDelegate.projects)
                .tint(.brand)
        } label: {
            MenuBarLabel(projects: appDelegate.projects) { open in
                appDelegate.openBoardWindow = open
            }
        }
        .menuBarExtraStyle(.menu)
    }
}
