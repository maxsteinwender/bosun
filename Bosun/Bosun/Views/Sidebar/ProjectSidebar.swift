import AppKit
import SwiftUI

/// Left sidebar: all projects with counters for Review and Blocked.
/// A custom list instead of `List(.sidebar)`: only this way can the selection look calm,
/// and the macOS list no longer crashes on badly built rows.
struct ProjectSidebar: View {
    let projects: ProjectList
    /// Hides the sidebar (glass button top right, as in Freeform).
    var onToggle: (() -> Void)?
    var onSetup: () -> Void = {}
    var onAdd: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    SidebarItem(isSelected: selectedTag == ProjectList.startTag, action: { select(ProjectList.startTag) }) {
                        Label("Home", systemImage: "house")
                    }
                    .help("Recently opened projects")
                    SidebarItem(isSelected: selectedTag == ProjectList.activityTag, action: { select(ProjectList.activityTag) }) {
                        Label("Activity", systemImage: "clock.arrow.circlepath")
                    }
                    .help("All status changes from Git")

                    ForEach(projects.sections, id: \.title) { section in
                        Text(section.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                        ForEach(section.projects) { project in
                            SidebarItem(isSelected: selectedTag == project.path, action: { projects.select(project) }) {
                                ProjectRow(project: project, store: projects.store(for: project))
                            }
                            .contextMenu { contextMenu(for: project) }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
            // Arrow keys as in the macOS sidebar, without the blue focus ring.
            .focusable()
            .focusEffectDisabled()
            .onMoveCommand(perform: move)
        }
        // At the top in the sidebar toolbar, as in Freeform: add project and hide sidebar.
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Add Project", systemImage: "folder.badge.plus", action: onAdd)
                    .help("Add a backlog folder or repo (\(BosunShortcut.openBacklog.label))")
                if let onToggle {
                    Button("Hide Sidebar", systemImage: "sidebar.left", action: onToggle)
                        .help("Hide sidebar (\(BosunShortcut.toggleSidebar.label))")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button(action: onSetup) {
                        Label(Self.setupTitle, systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(GlassCapsuleButtonStyle())
                    .help("Set up a backlog in a repo")
                    Button("Settings", systemImage: "gearshape") { projects.showSettings() }
                        .buttonStyle(HeaderIconButtonStyle())
                        .help("Settings (\(BosunShortcut.settings.label))")
                }
            }
            .padding(10)
        }
    }

    @ViewBuilder
    private func contextMenu(for project: Project) -> some View {
        if let store = projects.store(for: project), case .held(.otherCommits(let waiting)) = store.pushState, let root = store.repoRoot {
            Button(waiting == 1 ? "Push 1 Commit" : "Push \(waiting) Commits") { store.pushQueue.pushEverything(root) }
            Divider()
        }
        // Sync with the remote.
        if let store = projects.store(for: project), let host = store.remoteHost {
            Button("Update") { Task { await store.updateFromRemote() } }
            if let url = host.webURL {
                Button("Open on \(host.displayName)") { NSWorkspace.shared.open(url) }
            }
            Divider()
        }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([project.url]) }
        Divider()
        Button(project.origin == nil ? "Remove from List" : "Hide", role: .destructive) {
            projects.remove(project)
        }
    }

    /// Home, Activity and all projects in sidebar order.
    private var orderedTags: [String] {
        [ProjectList.startTag, ProjectList.activityTag] + projects.sections.flatMap { $0.projects.map(\.path) }
    }

    /// Minimum width at which "Set Up Backlog…" is fully readable: text in the font of the glass capsule,
    /// plus icon, capsule padding, gear and sidebar margin.
    static let minimumWidth: CGFloat = {
        let font = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .medium)
        let text = (setupTitle as NSString).size(withAttributes: [.font: font]).width
        let capsule = 16 + 6 + text + GlassCapsuleButtonStyle.horizontalPadding * 2
        let row = capsule + 8 + WindowHeaderMetrics.controlHeight + 10 * 2
        // Room for the margin that the macOS sidebar subtracts on its own.
        return (row + 16).rounded(.up)
    }()

    static let setupTitle = String(localized: "Set Up a Backlog")

    private var selectedTag: String { projects.selectedPath ?? ProjectList.startTag }

    private func select(_ tag: String) {
        if tag == ProjectList.startTag { projects.showStart() }
        if tag == ProjectList.activityTag { projects.showActivity() }
        if let project = projects.projects.first(where: { $0.path == tag }) { projects.select(project) }
    }

    private func move(_ direction: MoveCommandDirection) {
        let tags = orderedTags
        guard let index = tags.firstIndex(of: selectedTag) else { return }
        switch direction {
        case .up where index > 0: select(tags[index - 1])
        case .down where index < tags.count - 1: select(tags[index + 1])
        default: break
        }
    }
}

/// A sidebar entry with a calm selection: a subtle grey fill instead of the macOS bar,
/// and an even quieter one on hover.
private struct SidebarItem<Content: View>: View {
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var isHovered = false

    var body: some View {
        content
            .labelStyle(SidebarLabelStyle())
            .fontWeight(isSelected ? .semibold : .regular)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .background(
                .primary.opacity(isSelected ? 0.16 : isHovered ? 0.06 : 0),
                in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture(perform: action)
            .onHover { isHovered = $0 }
            // A tap gesture alone cannot be triggered by VoiceOver.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }
}

/// Grey icon with a fixed width so that the names line up.
private struct SidebarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .foregroundStyle(.secondary)
                .frame(width: 20)
            configuration.title
        }
    }
}

/// Full-width glass capsule, same height as the round header buttons.
struct GlassCapsuleButtonStyle: ButtonStyle {
    static let horizontalPadding: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Self.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: WindowHeaderMetrics.controlHeight)
            .contentShape(Capsule())
            .glassEffect(.regular.interactive(), in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// One row: name, end of the path and colored counters.
private struct ProjectRow: View {
    let project: Project
    let store: BoardStore?

    var body: some View {
        HStack(spacing: 6) {
            Label(project.name, systemImage: "folder")
                .lineLimit(1)
            Spacer(minLength: 4)
            if let store, store.needsSetup {
                // Not an error, just a missing first step: no warning icon, no numbers.
                // An icon instead of text, because the text was cut off at normal width.
                Image(systemName: "circle.dashed")
                    .foregroundStyle(.secondary)
                    .help("Not set up: no backlog yet. Select the project and set it up.")
                    .accessibilityLabel("Not set up")
            } else if let store {
                if store.claudeActivity.isActive {
                    ClaudeWorkingIcon(size: 16)
                        .help(store.claudeActivity.ticketID.map { "Claude is working on \($0)" as LocalizedStringKey }
                            ?? "Claude is working in this project")
                }
                RemoteIndicator(state: store.remoteState, place: store.remotePlace, lastCheck: store.lastRemoteCheck)
                PushIndicator(state: store.pushState)
                CountBadge(count: count(store, "review"), color: .purple, help: "Review")
                CountBadge(count: count(store, "blocked"), color: .red, help: String(localized: "Blocked"))
            }
        }
        .help(project.path)
    }

    private func count(_ store: BoardStore, _ status: String) -> Int {
        store.tickets(withStatus: status).count
    }
}

/// Small icon while commits are waiting to be pushed or the push failed.
struct PushIndicator: View {
    let state: PushQueue.State

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .pushing:
            Image(systemName: "arrow.up.circle")
                .foregroundStyle(.secondary)
                .symbolEffect(.pulse)
                .help("Pushing")
        case .waitingForUpdate:
            Image(systemName: "arrow.up.circle")
                .foregroundStyle(.secondary)
                .help("Waiting for an update, then Bosun pushes on its own.")
        case .held(.otherCommits):
            Image(systemName: "arrow.up.circle.dotted")
                .foregroundStyle(.secondary)
                .help("Not pushed: this repo has commits that are not from Bosun. Push them yourself or with a right-click.")
        case .held(.noUpstream):
            Image(systemName: "arrow.up.circle.dotted")
                .foregroundStyle(.secondary)
                .help("Not pushed: this branch is not on the remote yet. Push it once yourself, then Bosun goes on.")
        case .failed(let reason):
            Image(systemName: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
                .foregroundStyle(.red)
                .help("Push failed: \(reason). Bosun will try again.")
        }
    }
}

/// Colored counter, e.g. for Review and Blocked. Invisible at 0.
struct CountBadge: View {
    let count: Int
    let color: Color
    let help: String

    var body: some View {
        if count > 0 {
            Text(count, format: .number)
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(color, in: Capsule())
                .help("\(count) \(help)")
                .accessibilityLabel("\(count) \(help)")
        }
    }
}

#Preview("With project folders") {
    ProjectSidebar(projects: PreviewData.discoveredProjectList, onToggle: {})
        .frame(width: 250)
        .background(Color.boardBackground)
        .frame(height: 450)
}

#Preview("Syncing with the Remote") {
    ProjectSidebar(projects: PreviewData.remoteProjectList, onToggle: {})
        .frame(width: 250)
        .background(Color.boardBackground)
        .frame(height: 400)
}

#Preview("Project without backlog") {
    ProjectSidebar(projects: PreviewData.unsetProjectList, onToggle: {})
        .frame(width: 250)
        .background(Color.boardBackground)
        .frame(height: 400)
}

#Preview("Three projects") {
    ProjectSidebar(projects: PreviewData.projectList, onToggle: {})
        .frame(width: 250)
        .background(Color.boardBackground)
        .frame(height: 400)
}
