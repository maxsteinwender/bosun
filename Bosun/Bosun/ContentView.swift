import SwiftUI
import UniformTypeIdentifiers

/// Contents of the main window: the projects on the left, the selected project's board on the right.
struct ContentView: View {
    let projects: ProjectList

    @State private var isChoosingFolder = false
    /// "Set Up Backlog…" is open. A new ID per invocation so the card starts fresh.
    @State private var backlogSetup: UUID?
    @AppStorage(ColumnStyle.storageKey) private var columnStyle: ColumnStyle = .color
    @AppStorage(ChangeAlert.storageKey) private var showsChangeToasts = true
    @AppStorage(Self.sidebarKey) private var showsSidebar = true
    @AppStorage(WelcomeView.storageKey) private var hasSeenWelcome = false
    /// Sidebar visibility as state that header and sidebar read together.
    /// Persisted further down under `showsSidebar`.
    @State private var sidebarVisibility: NavigationSplitViewVisibility?

    static let sidebarKey = "showsSidebar"
    /// Minimum sidebar width: wide enough that "Set Up Backlog…" is fully readable.
    /// The only way to get narrower is to hide it completely.
    static var sidebarMinWidth: CGFloat { ProjectSidebar.minimumWidth }
    static let sidebarIdealWidth: CGFloat = 270

    var body: some View {
        // macOS 26 sidebar with its Liquid Glass, the header is the macOS toolbar.
        // That way macOS itself centers the traffic lights on the header.
        NavigationSplitView(columnVisibility: columnVisibility) {
            ProjectSidebar(projects: projects, onToggle: toggleSidebar, onSetup: openBacklogSetup) { isChoosingFolder = true }
                // macOS doesn't honor the column width alone; the minimum width on the content it does.
                .frame(minWidth: Self.sidebarMinWidth)
                .navigationSplitViewColumnWidth(min: Self.sidebarMinWidth, ideal: max(Self.sidebarIdealWidth, Self.sidebarMinWidth), max: 480)
                // Own button instead of the macOS one: that one animates, Bosun toggles instantly.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .environment(\.headerContext, HeaderContext(projects: projects, showsSidebar: isSidebarVisible, toggleSidebar: toggleSidebar))
                .overlay(alignment: .topTrailing) { changeToast }
                .overlay(alignment: .topTrailing) { setupCard }
                .animation(.spring(duration: 0.28), value: backlogSetup)
                .animation(.spring(duration: 0.3), value: projects.changeAlert)
                .background(Color.boardBackground)
        }
        // No window title in the middle, only the title pill. The board background extends under the toolbar.
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(minWidth: 1000, minHeight: 500)
        .navigationTitle(windowTitle)
        .environment(\.columnStyle, columnStyle)
        .focusedSceneValue(\.openFolder, OpenFolderAction { isChoosingFolder = true })
        .focusedSceneValue(\.toggleSidebar, SidebarAction(action: toggleSidebar))
        .focusedSceneValue(\.setupBacklog, SidebarAction(action: openBacklogSetup))
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            Task { await projects.add(url) }
        }
        .sheet(isPresented: Bindable(projects).showsWelcome) {
            WelcomeView(projects: projects) { projects.showsWelcome = false }
        }
        .onAppear(perform: welcomeIfNew)
    }

    /// First launch: there is nothing to show yet, so explain first. Anyone who already has projects never sees this.
    private func welcomeIfNew() {
        guard !hasSeenWelcome, !AppDelegate.isRunningTests else { return }
        hasSeenWelcome = true
        projects.showsWelcome = projects.projects.isEmpty && projects.roots.isEmpty
    }

    private var isSidebarVisible: Bool { (sidebarVisibility ?? storedVisibility) != .detailOnly }
    private var storedVisibility: NavigationSplitViewVisibility { showsSidebar ? .all : .detailOnly }

    /// macOS column visibility, in both directions: if macOS hides the sidebar itself
    /// (dragged to the edge), Bosun remembers that too.
    private var columnVisibility: Binding<NavigationSplitViewVisibility> {
        Binding(
            get: { sidebarVisibility ?? storedVisibility },
            set: { visibility in
                sidebarVisibility = visibility
                showsSidebar = visibility != .detailOnly
            }
        )
    }

    /// Instantly, without animation, as in Claude Desktop (the animation felt restless).
    private func toggleSidebar() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            columnVisibility.wrappedValue = isSidebarVisible ? .detailOnly : .all
        }
    }

    private func openBacklogSetup() {
        backlogSetup = UUID()
    }

    /// The "Set Up Backlog…" card, on the right above the content like the ticket detail.
    @ViewBuilder
    private var setupCard: some View {
        if let backlogSetup {
            DetailCard {
                BacklogSetupCard(folder: nil, onInstall: { setup, folder in
                    await projects.installBacklog(setup, in: folder)
                }, onDone: { self.backlogSetup = nil })
                .id(backlogSetup)
            }
            .padding(10)
            .transition(.offset(x: 120).combined(with: .opacity))
        }
    }

    /// For Mission Control and the Window menu; what's visible instead is the title pill.
    private var windowTitle: String {
        if projects.showsSettings { return String(localized: "Settings") }
        if projects.showsHelp { return String(localized: "Help") }
        if projects.showsActivity { return String(localized: "Activity") }
        return projects.selected?.name ?? "Bosun"
    }

    @ViewBuilder
    private var detail: some View {
        if projects.showsSettings {
            SettingsView(projects: projects)
                .readableWidth()
                .windowToolbar()
        } else if projects.showsHelp {
            HelpView(projects: projects)
                .readableWidth()
                .windowToolbar()
        } else if projects.showsActivity {
            ActivityView(projects: projects)
        } else if let project = projects.selected, let store = projects.store(for: project) {
            if store.lastLoaded == nil {
                // The first scan is still running. If macOS is asking for access to the folder, only this part waits.
                ProgressView("Loading \(project.name)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .windowToolbar()
            } else if store.needsSetup, let folder = store.setupFolder {
                // No backlog yet: set it up first, then the board.
                BacklogSetupPage(projectName: project.name, folder: folder) { setup, folder in
                    await projects.installBacklog(setup, in: folder, replacing: project.path)
                }
                .id(project.path)
                .windowToolbar()
            } else {
                // `.id`: when switching projects the board starts fresh (selection, dragging, scroll position).
                BoardView(store: store)
                    .id(project.path)
            }
        } else {
            StartView(projects: projects, onSetup: openBacklogSetup) { isChoosingFolder = true }
                .windowToolbar()
        }
    }

    @ViewBuilder
    private var changeToast: some View {
        if showsChangeToasts, let alert = projects.changeAlert {
            ChangeToast(
                alert: alert,
                projectName: { projects.project(atPath: $0)?.name ?? "" },
                onSelect: { change in
                    projects.reveal(projectPath: change.projectPath, fileName: change.fileName)
                    projects.dismissChangeAlert(alert.id)
                },
                onDismiss: { projects.dismissChangeAlert(alert.id) }
            )
            .padding()
            .transition(.move(edge: .top).combined(with: .opacity))
            // Every new change in the same notice restarts the timer.
            .task(id: alert.updated) {
                try? await Task.sleep(for: .seconds(6))
                projects.dismissChangeAlert(alert.id)
            }
        }
    }

}

extension View {
    /// Glass surface with a denser tint so text on it stays readable, especially in dark mode.
    func readableGlass(in shape: some Shape) -> some View {
        modifier(ReadableGlass(shape: shape))
    }
}

/// In an inactive window macOS turns glass gray and so clear that the board shows through the text.
/// Bosun often sits next to another app, so a solid surface covers the glass then.
private struct ReadableGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        content
            .background(Color.inactiveGlass.opacity(appearsActive ? 0 : 1), in: shape)
            .glassEffect(.regular.tint(.glassTint), in: shape)
    }
}

extension Color {
    /// Tint of the glass surfaces: almost white in light mode, a dense anthracite in dark mode.
    static let glassTint = Color(nsColor: NSColor(name: "glassTint") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.17, alpha: 0.82)
            : NSColor(white: 1, alpha: 0.62)
    })

    /// Stands in for the glass in an inactive window, as close as possible to how the active glass looks.
    static let inactiveGlass = Color(nsColor: NSColor(name: "inactiveGlass") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.08, alpha: 1)
            : NSColor(white: 1, alpha: 1)
    })

    /// Window background behind board and sidebar: a cool gray in light mode, almost black in dark mode.
    static let boardBackground = Color(nsColor: NSColor(name: "boardBackground") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.12, alpha: 1)
            : NSColor(red: 0.95, green: 0.95, blue: 0.965, alpha: 1)
    })
}

#Preview("Mit Projekten") {
    ContentView(projects: PreviewData.projectList)
        .frame(width: 1400, height: 700)
}

#Preview("Projekt ohne Backlog") {
    ContentView(projects: PreviewData.unsetProjectList)
        .frame(width: 1400, height: 760)
}

#Preview("Mit Projektordnern") {
    ContentView(projects: PreviewData.discoveredProjectList)
        .frame(width: 1400, height: 700)
}

#Preview("Mit Hinweis") {
    let projects = PreviewData.projectList
    projects.receive(PreviewData.changeAlert(count: 1).changes, fromProject: PreviewData.backlogURL.path(percentEncoded: false))
    return ContentView(projects: projects)
        .frame(width: 1400, height: 700)
}

#Preview("Einstellungen als Seite") {
    let projects = PreviewData.discoveredProjectList
    projects.showSettings()
    return ContentView(projects: projects)
        .frame(width: 1400, height: 800)
}

#Preview("Hilfe als Seite") {
    let projects = PreviewData.discoveredProjectList
    projects.showHelp()
    return ContentView(projects: projects)
        .frame(width: 1400, height: 800)
}

#Preview("Ohne Projekte") {
    ContentView(projects: ProjectList(projects: [], stores: [:], selectedPath: nil))
        .frame(width: 1000, height: 500)
}
