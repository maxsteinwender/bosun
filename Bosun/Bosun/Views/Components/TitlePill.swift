import AppKit
import SwiftUI

/// Title on the left of the header: icon, name and count. A click opens a menu to switch.
struct TitlePill: View {
    let projects: ProjectList

    var body: some View {
        Menu {
            // Where the project comes from, with link and sync.
            if let store = projects.selectedStore, let host = store.remoteHost {
                Section("\(host.displayName) · \(host.path)") {
                    if let url = host.webURL {
                        Button("Open on \(host.displayName)", systemImage: "arrow.up.right.square") { NSWorkspace.shared.open(url) }
                    }
                    Button("Update", systemImage: "arrow.triangle.2.circlepath") { Task { await store.updateFromRemote() } }
                    Text(Self.lastCheckText(store.lastRemoteCheck))
                }
            }
            Button("Home", systemImage: "house") { projects.showStart() }
            Button("Activity", systemImage: "clock.arrow.circlepath") { projects.showActivity() }
            Button("Settings", systemImage: "gearshape") { projects.showSettings() }
            Button("Help", systemImage: "questionmark.circle") { projects.showHelp() }
            ForEach(projects.sections, id: \.title) { section in
                Section(section.title) {
                    ForEach(section.projects) { project in
                        Button(project.name, systemImage: project.path == projects.selectedPath ? "checkmark" : "folder") {
                            projects.select(project)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(title)
                    .fontWeight(.semibold)
                if let detail {
                    Text(detail)
                        .foregroundStyle(.secondary)
                }
                if let host = projects.selectedStore?.remoteHost {
                    RemoteHostIcon(host: host)
                        .foregroundStyle(.secondary)
                }
            }
            // Glass and height come from the toolbar. More room on the right, or the GitHub mark sticks to the capsule
            // edge.
            .padding(.leading, 6)
            .padding(.trailing, 14)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Switch project")
    }

    static func lastCheckText(_ date: Date?) -> String {
        guard let date else { return String(localized: "Not synced yet") }
        return String(localized: "Last synced \(date.formatted(.relative(presentation: .named)))")
    }

    private var symbol: String {
        if projects.showsSettings { return "gearshape" }
        if projects.showsHelp { return "questionmark.circle" }
        if projects.showsActivity { return "clock.arrow.circlepath" }
        return projects.selected == nil ? "house" : "rectangle.split.3x1"
    }

    private var title: String {
        if projects.showsSettings { return String(localized: "Settings") }
        if projects.showsHelp { return String(localized: "Help") }
        if projects.showsActivity { return String(localized: "Activity") }
        return projects.selected?.name ?? "Bosun"
    }

    private var detail: String? {
        guard let store = projects.selectedStore, store.lastLoaded != nil else { return nil }
        return store.ticketCount == 1 ? String(localized: "1 ticket") : String(localized: "\(store.ticketCount) tickets")
    }
}

#Preview("Project") {
    TitlePill(projects: PreviewData.projectList)
        .padding()
}

#Preview("Project with GitHub") {
    TitlePill(projects: PreviewData.remoteProjectList)
        .padding()
}

#Preview("Start page") {
    TitlePill(projects: ProjectList(projects: [], stores: [:], selectedPath: nil))
        .padding()
}
