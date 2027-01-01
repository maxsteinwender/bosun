import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Welcome on first launch: first what Bosun is, then the first step.
/// Appears only while there is no project yet, and any time via the Help menu.
struct WelcomeView: View {
    /// Key in the app settings: already seen.
    static let storageKey = "hasSeenWelcome"

    let projects: ProjectList
    var isGitInstalled = GitClient.executableURL != nil
    /// What the view starts with. Only previews set something else.
    @State var step = Step.introduction
    var onDone: () -> Void = {}

    enum Step { case introduction, firstProject }

    private enum Choice { case root, project }
    @State private var choice = Choice.root
    @State private var isChoosingFolder = false
    @State private var isWorking = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            switch step {
            case .introduction: introduction
            case .firstProject: firstProject
            }
        }
        .padding(.horizontal, 44)
        .padding(.top, 40)
        .padding(.bottom, 28)
        .frame(width: 560)
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            run {
                switch choice {
                case .root: await projects.addRoot(url)
                case .project: await projects.add(url)
                }
            }
        }
    }

    // MARK: Step 1

    private var introduction: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 88, height: 88)
                    .accessibilityHidden(true)
                Text("Welcome to Bosun")
                    .font(.largeTitle.weight(.semibold))
                Text("A Kanban board for the tickets in your repos.")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 20) {
                feature("doc.text", "Your files stay the source",
                        "Every ticket is a Markdown file in your repo. Bosun has no database and no account.")
                feature("hand.draw", "Move cards, get commits",
                        "Drag a card to another column. Bosun changes one line in the file, commits it and pushes in the background.")
                feature("sparkles", "Made for working with AI agents",
                        "See what Claude Code is working on, and hand over a ticket with one click.")
            }
            Button("Continue") { step = .firstProject }
                .buttonStyle(.borderedProminent)
                .tint(.accentFill)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(Color.brand)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Step 2

    private var firstProject: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("Where are your projects?")
                    .font(.title.weight(.semibold))
                Text("You can change this later in the settings.")
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 10) {
                option("folder.badge.gearshape", "Choose a projects folder",
                       "Bosun finds every repo with a backlog in it, now and later.") { choose(.root) }
                option("folder.badge.plus", "Open one repo",
                       "No backlog yet? Bosun sets one up in the next step.") { choose(.project) }
                option("rectangle.split.3x1", "Try the sample board",
                       "Ten example tickets to play with. Nothing in your repos changes.") { openSample() }
            }
            .disabled(isWorking)

            if let failure {
                Label(failure, systemImage: "xmark.octagon.fill")
                    .font(.callout)
                    .foregroundStyle(Color.redText)
            }
            if !isGitInstalled {
                GitMissingNotice()
                    .padding(14)
                    .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            }
            Text("macOS asks once whether Bosun may access the folder. Your files never leave your Mac, except to your own Git remote.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Back") { step = .introduction }
                Spacer()
                if isWorking { ProgressView().controlSize(.small) }
                Button("Skip", action: onDone)
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private func option(
        _ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(Color.brand)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(text)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(OptionButtonStyle())
    }

    private func choose(_ choice: Choice) {
        self.choice = choice
        isChoosingFolder = true
    }

    private func openSample() {
        run {
            do {
                await projects.add(try await SampleBacklog.createInBackground())
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    /// Runs the chosen way and closes the window if it worked.
    private func run(_ work: @escaping () async -> Void) {
        failure = nil
        isWorking = true
        Task {
            await work()
            isWorking = false
            if failure == nil { onDone() }
        }
    }
}

/// Large choice area that reacts to hover and press.
private struct OptionButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                .primary.opacity(configuration.isPressed ? 0.12 : isHovered ? 0.08 : 0.04),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .onHover { isHovered = $0 }
    }
}

#Preview("Step 1") {
    WelcomeView(projects: ProjectList(projects: [], stores: [:], selectedPath: nil), isGitInstalled: true)
}

#Preview("Step 2") {
    WelcomeView(projects: ProjectList(projects: [], stores: [:], selectedPath: nil), isGitInstalled: true, step: .firstProject)
}

#Preview("Step 2, without Git, dark") {
    WelcomeView(projects: ProjectList(projects: [], stores: [:], selectedPath: nil), isGitInstalled: false, step: .firstProject)
        .preferredColorScheme(.dark)
}
