import SwiftUI

/// "Set Up a Backlog": choose a folder, enter prefix, name and targets. Bosun creates the missing
/// templates, or copies an install prompt for Claude Code. Appears as a card in the window, like "New Ticket".
struct BacklogSetupCard: View {
    var folder: URL?
    /// Sets up and returns the error text on failure. Provided by the project list.
    var onInstall: (BacklogSetup, URL) async -> String? = { _, _ in nil }
    var onDone: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Set Up a Backlog")
                    .font(.system(size: 22, weight: .bold))
                Spacer()
                CloseButton(action: onDone)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 4)

            BacklogSetupForm(folder: folder, onInstall: onInstall, onDone: onDone)
        }
    }
}

#Preview("Folder selected") {
    DetailCard {
        BacklogSetupCard(folder: URL(filePath: "/Users/robin/Projects/acme-website", directoryHint: .isDirectory))
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
}

#Preview("No folder, dark") {
    DetailCard {
        BacklogSetupCard(folder: nil)
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
    .preferredColorScheme(.dark)
}

#Preview("README already there") {
    let folder = FileManager.default.temporaryDirectory.appending(path: "bosun-preview-setup", directoryHint: .isDirectory)
    try? FileManager.default.createDirectory(at: folder.appending(path: "backlog"), withIntermediateDirectories: true)
    try? Data("# Old".utf8).write(to: folder.appending(path: "backlog/README.md"))
    return DetailCard {
        BacklogSetupCard(folder: folder)
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
}
