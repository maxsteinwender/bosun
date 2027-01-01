import SwiftUI

/// Help › Bosun Help (⌘?) and the help button in the header.
/// A page in the window, laid out like Settings: grouped sections with heading and footer.
/// What can change (shortcuts, search depth) comes from the code, so the help does not go stale.
struct HelpView: View {
    let projects: ProjectList

    var body: some View {
        Form {
            shortcutsSection
            projectsSection
            remoteSection
            trashSection
            claudeSection
            formatSection
            feedbackSection
        }
        .formStyle(.grouped)
        // Like Settings: on the window background instead of its own.
        .scrollContentBackground(.hidden)
    }

    // MARK: Keyboard shortcuts

    /// Keys without their own menu item.
    static let otherKeys: [(title: String, key: String)] = [
        (String(localized: "Confirm a dialog, e.g. create a ticket"), "↩"),
        (String(localized: "Close a dialog, clear the search"), "⎋"),
        (String(localized: "Move through the sidebar"), "↑ ↓"),
    ]

    private var shortcutsSection: some View {
        Section {
            ForEach(BosunShortcut.Group.allCases) { group in
                ForEach(group.shortcuts) { shortcut in
                    keyRow(shortcut.title, shortcut.label, group: group.title)
                }
            }
            ForEach(Self.otherKeys, id: \.title) { entry in
                keyRow(entry.title, entry.key, group: nil)
            }
        } header: {
            Text("Keyboard Shortcuts")
        } footer: {
            footer("All shortcuts are in the menus as well. Those under “Menu Bar Icon” work in the menu of the Bosun icon at the top right.")
        }
    }

    private func keyRow(_ title: String, _ key: String, group: String?) -> some View {
        LabeledContent {
            // System font instead of `.monospaced()`: there ⌃ looks like ^.
            Text(key)
                .foregroundStyle(.secondary)
        } label: {
            Text(title)
            if let group {
                Text(group)
            }
        }
    }

    // MARK: Finding projects

    private var projectsSection: some View {
        Section {
            item("folder.badge.gearshape", "Project Folders",
                 "In the settings you choose folders in which Bosun looks for repos on its own. The repos it finds appear in the sidebar.")
            item("square.stack.3d.down.right", "Search depth",
                 "Bosun looks \(ProjectDiscovery.maxDepth) levels deep: project folder › repo › `docs` › `backlog`. If a repo is deeper, add the folder above it as a project folder of its own.")
            item("checklist", "What counts as a backlog",
                 "`backlog/` with tickets or a `board.yml`, otherwise `docs/backlog/`, otherwise `docs/tickets/` with a `board.yml`.")
            item("plus.rectangle.on.folder", "A single repo",
                 "With \(BosunShortcut.openBacklog.label) you pick a repo directly. Bosun finds the backlog folder inside it.")
            item("eye.slash", "Hide",
                 "Right-click a found project in the sidebar to hide it. You get it back in the settings.")
            HStack {
                Button("Open Settings") { projects.showSettings() }
                Spacer()
                Button("Scan for Projects Again") { Task { await projects.discover() } }
                    .disabled(projects.roots.isEmpty)
            }
        } header: {
            Text("Finding Projects")
        }
    }

    // MARK: Sync with the remote

    private var remoteSection: some View {
        Section {
            item("arrow.down.circle", "Bosun pulls tickets on its own",
                 "If only ticket files arrive from the remote, Bosun pulls them on its own. You can turn this off in the settings under “Sync”.")
            item("chevron.left.forwardslash.chevron.right", "Code only on request",
                 "If code is coming along too, Bosun shows a notice with a button. Nothing is pulled until you click it.")
            item("arrow.up.circle", "Your own changes",
                 "Bosun commits status changes and new tickets right away and pushes them in the background. If commits that are not from Bosun are waiting too, nothing goes out until you push, e.g. with a right-click on the project. The arrow icon in the sidebar shows the state.")
            item("hand.raised", "What Bosun never does",
                 "No force, no reset, no stash, no branch switching. Whatever Git cannot merge cleanly is left to you.")
            item("key", "Signing in",
                 "Bosun uses the Git sign-in of this Mac. It has no sign-in of its own.")
            Button("Open Settings") { projects.showSettings() }
        } header: {
            Text("Syncing with the Remote")
        }
    }

    // MARK: Trash

    private var trashSection: some View {
        Section {
            item("trash", "Sorting out",
                 "Drag a card into the Trash column or right-click it and choose “Move to Trash”. The file moves to the `trash:` folder from `board.yml`.")
            item("arrow.uturn.backward", "Put Back",
                 "Right-click the card in the trash and choose “Put Back”.")
            item("info.circle", "Without a trash",
                 "If `board.yml` has no `trash:` entry, there is no trash. Bosun never deletes a file.")
        } header: {
            Text("Trash")
        }
    }

    // MARK: Handing over to Claude

    private var claudeSection: some View {
        Section {
            item("doc.on.clipboard", "\(BosunShortcut.copyStartPrompt.title) (\(BosunShortcut.copyStartPrompt.label))",
                 "Copies the prompt for the selected ticket: `/ticket <ID>` if the repo has this command, otherwise a sentence with the file and the rules.")
            item("arrow.up.forward.app", "\(BosunShortcut.openInClaude.title) (\(BosunShortcut.openInClaude.label))",
                 "Opens a new Claude Code session in the repo with the prompt filled in. You send it yourself.")
            item("nosign", "Not handed over",
                 "Finished tickets and tickets in the trash.")
            item("sparkles", "What Claude is working on",
                 "Under `~/.claude/projects/` Bosun only reads when a session was last written to. It installs nothing and stores nothing.")
            item("bell", "Alerts and notifications",
                 "When someone else changes a status, an alert appears. When a ticket moves to review, you get a notification. You can turn both off in the settings.")
        } header: {
            Text("Handing Over to Claude")
        }
    }

    // MARK: Backlog format

    static let boardExample = """
    columns:
      - { status: open, title: Open, symbol: circle, color: green }
      - { status: review, title: Review, symbol: eye, color: purple }
      - { status: done, title: Done, color: gray }
    done: { status: done, folder: done }   # folder optional
    trash: { folder: trash }               # optional
    transitions: any
    """

    private var formatSection: some View {
        Section {
            item("doc.text", "A ticket is a file",
                 "Markdown with frontmatter (`id`, `title`, `status` …). Bosun only changes frontmatter lines, never the text below.")
            item("tablecells", "`board.yml`",
                 "Defines columns, colors, symbols and allowed transitions. Without a `folder` under `done`, finished tickets stay where they are.")
            Text(Self.boardExample)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .foregroundStyle(.secondary)
            item("number", "IDs",
                 "With a prefix like `APP-64` or just a number like `003`. \(BosunShortcut.newTicket.label) continues the way the existing tickets do it.")
            item("doc.richtext", "Template for new tickets",
                 "If the `README.md` of the backlog shows a ticket as a Markdown code block with frontmatter, \(BosunShortcut.newTicket.label) uses its fields and sections.")
            item("wand.and.stars", "Set Up a Backlog",
                 "If a repo has no backlog yet, “File › Set Up Backlog…” creates the folder, `board.yml`, a README and commands for Claude Code.")
        } header: {
            Text("Backlog Format")
        }
    }

    // MARK: Feedback

    private var feedbackSection: some View {
        Section {
            item("ladybug", "Something is broken",
                 "Opens a form on GitHub with your Bosun and macOS version filled in. Nothing is sent until you submit it there.")
            item("lightbulb", "Something is missing",
                 "Describe what you are trying to do and what gets in the way.")
            HStack {
                Link("Report a Problem", destination: AppInfo.reportProblemURL)
                Spacer()
                Link("Suggest an Idea", destination: AppInfo.suggestIdeaURL)
            }
            // Looks like the buttons in the other sections.
            .buttonStyle(.bordered)
        } header: {
            Text("Feedback")
        } footer: {
            footer("You need a GitHub account. Issues are public, so leave out anything private from your tickets.")
        }
    }

    // MARK: Building blocks

    /// A row as in Settings: icon, title, explanation below. Backticks become code.
    private func item(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(Color.brand)
        }
    }

    private func footer(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

#Preview("Help") {
    HelpView(projects: PreviewData.discoveredProjectList)
        .frame(width: 640, height: 900)
}

#Preview("Help, dark") {
    HelpView(projects: PreviewData.discoveredProjectList)
        .frame(width: 640, height: 900)
        .preferredColorScheme(.dark)
}

#Preview("Help, narrow, no project folders") {
    HelpView(projects: PreviewData.projectList)
        .frame(width: 420, height: 900)
}
