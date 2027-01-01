import SwiftUI

/// Settings › Sync: turn automatic pulling on or off; per project the remote and the last sync.
struct RemoteSettingsSection: View {
    let projects: ProjectList
    @AppStorage(BoardStore.autoPullKey) private var autoPull = true

    var body: some View {
        Section {
            Toggle("Pull new tickets automatically", isOn: $autoPull)
            ForEach(projects.projects.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) { project in
                if let store = projects.store(for: project) {
                    RemoteProjectRow(name: project.name, store: store)
                }
            }
        } header: {
            Text("Sync")
        } footer: {
            Text("If only tickets arrive, Bosun pulls them on its own. If code is coming along too, Bosun shows a notice with a button. Bosun uses the Git sign-in of this Mac and has no sign-in of its own.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Project, remote address and time of the last sync.
    private struct RemoteProjectRow: View {
        let name: String
        let store: BoardStore

        var body: some View {
            LabeledContent {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name)
                        Text(address)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                } icon: {
                    if let host = store.remoteHost {
                        RemoteHostIcon(host: host)
                    } else {
                        Image(systemName: "folder")
                    }
                }
            }
        }

        private var address: String {
            guard let host = store.remoteHost else { return String(localized: "no remote, nothing to sync") }
            return host.provider == .local ? host.path : "\(host.host)/\(host.path)"
        }

        private var status: String {
            if case .unreachable = store.remoteState { return String(localized: "not reachable") }
            guard store.remoteHost != nil, let date = store.lastRemoteCheck else { return "–" }
            return date.formatted(.relative(presentation: .named))
        }
    }
}

#Preview("GitHub, GitLab, offline") {
    Form { RemoteSettingsSection(projects: PreviewData.remoteProjectList) }
        .formStyle(.grouped)
        .frame(width: 640, height: 380)
}

#Preview("No projects") {
    Form { RemoteSettingsSection(projects: ProjectList(projects: [], stores: [:], selectedPath: nil)) }
        .formStyle(.grouped)
        .frame(width: 640, height: 200)
}
