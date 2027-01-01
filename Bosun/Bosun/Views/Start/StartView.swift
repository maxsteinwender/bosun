import AppKit
import SwiftUI

/// Start page on launch: recently opened projects and "Add Project".
struct StartView: View {
    let projects: ProjectList
    var onSetup: () -> Void = {}
    var onAdd: () -> Void = {}

    /// The start page shows no more; the rest is in the sidebar.
    static let maxRecent = 6

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header

                if projects.projects.isEmpty {
                    Text("Choose the `backlog` folder of a repo or the repo itself. Bosun shows the tickets as a board and updates as soon as a file changes.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 420)
                } else {
                    recentList
                }

                HStack(spacing: 12) {
                    Button(action: onAdd) {
                        Label("Add Project…", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    // Area with white text: the stronger blue, in dark mode too.
                    .tint(.accentFill)
                    .help("Add a backlog folder or repo (\(BosunShortcut.openBacklog.label))")
                    Button(action: onSetup) {
                        Label("Set Up a Backlog", systemImage: "arrow.down.circle")
                    }
                    .help("Create the template in a repo without a backlog")
                }
                .controlSize(.large)
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Bosun")
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Bosun")
                .font(.largeTitle.weight(.semibold))
            Text("All tickets on deck.")
                .foregroundStyle(.secondary)
            Text(AppVersion.display())
                .font(.caption)
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        }
    }

    private var recentList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recently Opened")
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                let recent = Array(projects.recentProjects.prefix(Self.maxRecent))
                ForEach(recent) { project in
                    RecentProjectRow(project: project, store: projects.store(for: project)) {
                        projects.select(project)
                    }
                    if project.id != recent.last?.id {
                        Divider().padding(.leading, 48)
                    }
                }
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.separator)
            }
        }
        .frame(maxWidth: 560)
    }
}

/// One row: folder, name, path, counters and when last opened. A click opens the board.
private struct RecentProjectRow: View {
    let project: Project
    let store: BoardStore?
    var onOpen: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name)
                        .font(.body.weight(.medium))
                    Text(repoPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 12)

                if let store {
                    CountBadge(count: store.tickets(withStatus: "review").count, color: .purple, help: "Review")
                    CountBadge(count: store.tickets(withStatus: "blocked").count, color: .red, help: String(localized: "Blocked"))
                }

                Text(project.lastOpened, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 80, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isHovered ? Color.primary.opacity(0.05) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(project.path)
    }

    /// Repo path with ~ instead of the home folder.
    private var repoPath: String {
        let url = project.url.standardizedFileURL
        var repo = ["backlog", "tickets"].contains(url.lastPathComponent) ? url.deletingLastPathComponent() : url
        if url.lastPathComponent == "tickets", repo.lastPathComponent == "docs" { repo = repo.deletingLastPathComponent() }
        return (repo.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }
}

#Preview("With numbered backlog") {
    StartView(projects: PreviewData.numberedProjectList)
        .frame(width: 900, height: 700)
}

#Preview("With projects") {
    StartView(projects: PreviewData.projectList)
        .frame(width: 900, height: 700)
}

#Preview("No projects") {
    StartView(projects: ProjectList(projects: [], stores: [:], selectedPath: nil))
        .frame(width: 900, height: 500)
}

#Preview("Dark") {
    StartView(projects: PreviewData.projectList)
        .frame(width: 900, height: 700)
        .preferredColorScheme(.dark)
}
