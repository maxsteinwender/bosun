import SwiftUI
import UniformTypeIdentifiers

/// Form for "Set Up a Backlog": folder, prefix, name, targets, file list and the buttons below.
/// Shared by the card and the setup page of a project without a backlog.
struct BacklogSetupForm: View {
    @State var folder: URL?
    /// On the setup page the folder is fixed: it is that of the selected project.
    var isFolderFixed = false
    /// Sets up and returns the error text on failure. Provided by the project list.
    var onInstall: (BacklogSetup, URL) async -> String? = { _, _ in nil }
    var onDone: () -> Void = {}

    @State private var setup = BacklogSetup(folder: nil)
    /// Which templates already exist in the chosen folder.
    @State private var existing: Set<String> = []
    @State private var isChoosingFolder = false
    @State private var isInstalling = false
    @State private var didCopyPrompt = false
    /// Error of the last setup. Set from outside only for previews.
    @State var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    folderRow
                } footer: {
                    if !isFolderFixed {
                        Text("The repo or folder in which the backlog should live. Bosun overwrites nothing.")
                    }
                }
                Section {
                    TextField("Prefix", text: Binding(
                        get: { setup.prefix },
                        set: { setup.prefix = $0.uppercased() }
                    ), prompt: Text("e.g. APP"))
                    .help("In front of every ticket ID, e.g. APP-01. 1–6 uppercase letters.")
                    TextField("Project name", text: $setup.projectName, prompt: Text("For the heading of the README"))
                    TextField("Targets", text: $setup.targetsText, prompt: Text("e.g. App, Website, Repo"))
                        .help("Which parts of the project a ticket can concern, separated by commas")
                }
                Section("Files") {
                    ForEach(BacklogSetup.files) { file in
                        fileRow(file)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            footer
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { folder = url }
        }
        .task(id: folder) {
            guard let folder else { return }
            let suggestion = BacklogSetup(folder: folder)
            setup.prefix = suggestion.prefix
            setup.projectName = suggestion.projectName
            existing = await BacklogInstaller.existingInBackground(in: folder)
        }
        .onChange(of: folder) { failure = nil }
    }

    private var folderRow: some View {
        HStack {
            Image(systemName: "folder.fill")
                .foregroundStyle(Color.brand)
            if let folder {
                Text((folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(folder.path(percentEncoded: false))
            } else {
                Text("No folder selected")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !isFolderFixed {
                Button(folder == nil ? "Choose…" : "Change…") { isChoosingFolder = true }
            }
        }
    }

    private func fileRow(_ file: BacklogSetup.File) -> some View {
        let exists = existing.contains(file.path)
        return HStack {
            Image(systemName: exists ? "checkmark.circle" : "plus.circle.fill")
                .foregroundStyle(exists ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.green))
            Text(file.path)
                .font(.callout.monospaced())
                .foregroundStyle(exists ? .secondary : .primary)
            Spacer()
            if exists {
                Text("stays as it is")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var missingCount: Int {
        BacklogSetup.files.count - existing.count
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Group {
                if let failure {
                    Text(failure).foregroundStyle(Color.redText)
                } else if let problem = setup.problems.first, folder != nil || !setup.prefix.isEmpty {
                    Text(problem).foregroundStyle(Color.redText)
                } else if folder != nil, missingCount == 0 {
                    Text("Everything is already set up here.").foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                Pasteboard.copy(setup.installPrompt())
                withAnimation(.easeOut(duration: 0.15)) { didCopyPrompt = true }
            } label: {
                Label(didCopyPrompt ? "Copied" : "Copy Install Prompt", systemImage: didCopyPrompt ? "checkmark" : "doc.on.clipboard")
                    .contentTransition(.symbolEffect(.replace))
            }
            .disabled(!setup.problems.isEmpty)
            .help("Text for Claude Code: creates the same files in the repo")
            .task(id: didCopyPrompt) {
                guard didCopyPrompt else { return }
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(.easeOut(duration: 0.2)) { didCopyPrompt = false }
            }
            Button {
                guard let folder else { return }
                isInstalling = true
                failure = nil
                Task {
                    let error = await onInstall(setup, folder)
                    isInstalling = false
                    if let error { failure = error } else { onDone() }
                }
            } label: {
                if isInstalling { ProgressView().controlSize(.small) } else { Text("Set Up") }
            }
            .keyboardShortcut(.defaultAction)
            // Default button with white text: the stronger blue, in dark mode too.
            .tint(.accentFill)
            .disabled(folder == nil || !setup.problems.isEmpty || missingCount == 0 || isInstalling)
        }
        .padding()
    }
}
