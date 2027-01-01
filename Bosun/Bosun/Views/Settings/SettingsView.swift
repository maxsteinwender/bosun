import AppKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Bosun › Settings… (⌘,)
struct SettingsView: View {
    let projects: ProjectList
    @Bindable private var updater = AppUpdater.shared
    @State private var isChoosingRoot = false
    @AppStorage(ColumnStyle.storageKey) private var columnStyle: ColumnStyle = .color
    @AppStorage(ChangeAlert.storageKey) private var showsChangeToasts = true
    @AppStorage(ReviewNotifier.storageKey) private var notifiesOnReview = true
    @AppStorage(AppDelegate.menuBarKey) private var showsMenuBarExtra = true
    @AppStorage(ClaudeActivity.storageKey) private var showsClaudeActivity = true
    /// Has macOS denied notifications for Bosun?
    @State private var notificationsDenied = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            if GitClient.executableURL == nil {
                Section { GitMissingNotice() }
            }

            projectRootsSection

            Picker("Columns", selection: $columnStyle) {
                ForEach(ColumnStyle.allCases) { style in
                    Text(style.label).tag(style)
                }
            }
            .pickerStyle(.segmented)

            ColumnCustomizationSection(projects: projects)

            RemoteSettingsSection(projects: projects)

            Section {
                Toggle("Menu Bar Icon", isOn: $showsMenuBarExtra)
            } footer: {
                Text("With the icon, Bosun keeps running when you close the window. Quit with \(BosunShortcut.quit.label).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Alerts") {
                Toggle("Alert when a status is changed from outside", isOn: $showsChangeToasts)
                Toggle("Notification when a ticket moves to review", isOn: $notifiesOnReview)
                Toggle("Show what Claude is working on", isOn: $showsClaudeActivity)
                    .help("Bosun only looks at when Claude’s session logs were last written to and installs nothing.")
                if notifiesOnReview && notificationsDenied {
                    LabeledContent {
                        Button("System Settings…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    } label: {
                        Label("macOS is blocking notifications from Bosun.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                LabeledContent {
                    Button("About Bosun") { openWindow(id: AboutView.windowID) }
                } label: {
                    Text(verbatim: "Bosun")
                    Text(AppVersion.display())
                        .textSelection(.enabled)
                }
                if updater.isAvailable {
                    Toggle("Check for updates automatically", isOn: $updater.checksAutomatically)
                        .help("Once a day, Bosun asks GitHub for a new version.")
                }
            }
        }
        .formStyle(.grouped)
        // As a page in the window: on the window background instead of its own.
        .scrollContentBackground(.hidden)
        .fileImporter(isPresented: $isChoosingRoot, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            Task { await projects.addRoot(url) }
        }
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            notificationsDenied = settings.authorizationStatus == .denied
        }
    }
}

extension SettingsView {
    /// Project folders: Bosun searches them for repos with a backlog on its own.
    private var projectRootsSection: some View {
        Section {
            ForEach(projects.roots, id: \.self) { root in
                LabeledContent {
                    Button("Remove", systemImage: "minus.circle") {
                        Task { await projects.removeRoot(root) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Remove the project folder; its projects disappear from the sidebar")
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(URL(filePath: root).lastPathComponent)
                            Text((root as NSString).abbreviatingWithTildeInPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    } icon: {
                        Image(systemName: "folder")
                    }
                }
            }
            HStack {
                Button("Add Folder…") { isChoosingRoot = true }
                Spacer()
                if !projects.hiddenPaths.isEmpty {
                    Button("Show hidden (\(projects.hiddenPaths.count))") {
                        Task { await projects.unhideAll() }
                    }
                }
            }
        } header: {
            Text("Project Folders")
        } footer: {
            Text("Bosun finds every repo with a backlog inside and shows it in the sidebar.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview("With project folders") {
    SettingsView(projects: PreviewData.discoveredProjectList)
}

#Preview("No project folders") {
    SettingsView(projects: PreviewData.projectList)
}
