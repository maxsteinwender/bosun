import AppKit
import SwiftUI

/// The menu behind the menu bar icon: per project the counters and the review tickets.
struct MenuBarContent: View {
    let projects: ProjectList
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(projects.projects) { project in
            if let store = projects.store(for: project) {
                Section(header(project, store)) {
                    ForEach(store.tickets(withStatus: ReviewNotifier.reviewStatus)) { ticket in
                        Button("\(ticket.ticketID)  \(ticket.title)") {
                            showBoard()
                            projects.reveal(projectPath: project.path, fileName: ticket.fileURL.lastPathComponent)
                        }
                    }
                }
            }
        }
        if projects.projects.isEmpty {
            Text("No Projects Yet")
        }
        Divider()
        Button(BosunShortcut.showBosun.title) { showBoard() }
            .keyboardShortcut(.showBosun)
        Button(BosunShortcut.settings.title) {
            showBoard()
            projects.showSettings()
        }
        .keyboardShortcut(.settings)
        Divider()
        Button(BosunShortcut.quit.title) { NSApp.terminate(nil) }
            .keyboardShortcut(.quit)
    }

    private func header(_ project: Project, _ store: BoardStore) -> String {
        let review = store.tickets(withStatus: ReviewNotifier.reviewStatus).count
        let blocked = store.tickets(withStatus: "blocked").count
        let claude = store.claudeActivity.isActive ? " · Claude: \(store.claudeActivity.ticketID ?? String(localized: "working"))" : ""
        return String(localized: "\(project.name) · Review \(review) · Blocked \(blocked)") + claude
    }

    private func showBoard() {
        openWindow(id: BosunApp.boardWindowID)
        NSApp.activate()
    }
}

/// Bosun icon in the menu bar, next to it the number of review tickets across all projects.
struct MenuBarLabel: View {
    let projects: ProjectList
    /// Receives the function that opens the main window. The icon always lives, the window does not.
    var onOpenWindowAvailable: (@escaping () -> Void) -> Void = { _ in }
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let count = projects.count(withStatus: ReviewNotifier.reviewStatus)
        Group {
            // Custom icon (template: shape only, macOS tints it to match the menu bar).
            if count > 0 {
                Text("\(Image(.menuBarIcon)) \(count)")
            } else {
                Image(.menuBarIcon)
            }
        }
        .onAppear {
            onOpenWindowAvailable { openWindow(id: BosunApp.boardWindowID) }
        }
    }
}

#Preview("Menu") {
    VStack(alignment: .leading) {
        MenuBarContent(projects: PreviewData.projectList)
    }
    .padding()
    .frame(width: 420)
}

#Preview("Icon") {
    HStack(spacing: 20) {
        MenuBarLabel(projects: PreviewData.projectList)
        MenuBarLabel(projects: ProjectList(projects: [], stores: [:], selectedPath: nil))
    }
    .padding()
}

#Preview("Icon, dark, large") {
    HStack(spacing: 20) {
        MenuBarLabel(projects: PreviewData.projectList)
        MenuBarLabel(projects: ProjectList(projects: [], stores: [:], selectedPath: nil))
    }
    .padding()
    .scaleEffect(4)
    .frame(width: 400, height: 160)
    .preferredColorScheme(.dark)
}
