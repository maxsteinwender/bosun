import SwiftUI

/// Help › Bosun Help (⌘?) and the help button in the header.
/// A page in the window, laid out like Settings. Only what cannot be found out by using Bosun: shortcuts, and one sentence each
/// for the rules behind it. What can change (shortcuts, search depth) comes from the code, so the help does not go stale.
struct HelpView: View {
    let projects: ProjectList

    var body: some View {
        Form {
            shortcutsSection
            projectsSection
            syncSection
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
        Section("Keyboard Shortcuts") {
            ForEach(BosunShortcut.allCases) { shortcut in
                keyRow(shortcut.helpTitle, shortcut.label)
            }
            ForEach(Self.otherKeys, id: \.title) { entry in
                keyRow(entry.title, entry.key)
            }
        }
    }

    private func keyRow(_ title: String, _ key: String) -> some View {
        LabeledContent(title) {
            // System font instead of `.monospaced()`: there ⌃ looks like ^.
            Text(key)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Rules

    private var projectsSection: some View {
        Section("Finding Projects") {
            fact("folder.badge.gearshape", "Bosun looks \(ProjectDiscovery.maxDepth) levels deep inside your project folders.")
            fact("checklist", "A backlog is a folder `backlog/`, `docs/backlog/` or, with a `board.yml`, `docs/tickets/`.")
            HStack {
                Button("Open Settings") { projects.showSettings() }
                Spacer()
                Button("Scan for Projects Again") { Task { await projects.discover() } }
                    .disabled(projects.roots.isEmpty)
            }
        }
    }

    private var syncSection: some View {
        Section("Git and Claude") {
            fact("arrow.down.circle", "Bosun only pulls ticket files on its own. Code waits for your click.")
            fact("arrow.up.circle", "If your own commits are waiting too, Bosun pushes nothing until you do.")
            fact("hand.raised", "No force, no reset, no stash, no branch switching.")
            fact("sparkles", "To see what Claude is working on, Bosun only reads when a session was last written to.")
        }
    }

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
        Section("Backlog Format") {
            fact("doc.text", "Bosun only changes the frontmatter of a ticket, never the text below.")
            fact("doc.richtext", "New tickets follow the example ticket in the `README.md` of the backlog.")
            fact("tablecells", "`board.yml` defines columns, colors, symbols and allowed transitions:")
            Text(Self.boardExample)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Feedback

    private var feedbackSection: some View {
        Section("Feedback") {
            fact("globe", "Both open a form on GitHub. What you send there is public.")
            HStack {
                Link("Report a Problem", destination: AppInfo.reportProblemURL)
                Spacer()
                Link("Suggest an Idea", destination: AppInfo.suggestIdeaURL)
            }
            // Looks like the buttons in the other sections.
            .buttonStyle(.bordered)
        }
    }

    /// One sentence with an icon. Backticks become code.
    private func fact(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(Color.brand)
        }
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
