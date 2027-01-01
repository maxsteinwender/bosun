import SwiftUI

/// Shown instead of the board while a project has no backlog: what is missing, and right there the
/// "Set Up a Backlog" form for this folder. After setup the window shows the board on its own.
struct BacklogSetupPage: View {
    let projectName: String
    let folder: URL
    var onInstall: (BacklogSetup, URL) async -> String? = { _, _ in nil }
    /// For previews only: an error message below the form.
    var previewFailure: String?

    static let width: CGFloat = 560

    var body: some View {
        VStack(spacing: 24) {
            header
            BacklogSetupForm(folder: folder, isFolderFixed: true, onInstall: onInstall, failure: previewFailure)
                .frame(maxHeight: 470)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .readableGlass(in: RoundedRectangle(cornerRadius: 22))
        }
        .frame(width: Self.width)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.brand)
                .accessibilityHidden(true)
            Text("\(projectName) has no backlog yet")
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text("Bosun creates the template: a `backlog` folder with columns and rules, plus the commands for Claude Code. The board then appears here.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 460)
        }
    }
}

#Preview("Repo without backlog") {
    BacklogSetupPage(projectName: "website", folder: URL(filePath: "/Users/robin/Projects/website", directoryHint: .isDirectory))
        .frame(width: 900, height: 760)
        .background(Color.boardBackground)
}

#Preview("Long name, dark") {
    BacklogSetupPage(
        projectName: "customer-portal-relaunch-with-a-very-long-name-2027",
        folder: URL(filePath: "/Users/robin/Documents/Claude Code Projects/Customers/Very long folder names/customer-portal-relaunch-with-a-very-long-name-2027", directoryHint: .isDirectory)
    )
    .frame(width: 900, height: 760)
    .background(Color.boardBackground)
    .preferredColorScheme(.dark)
}

#Preview("Setup error") {
    BacklogSetupPage(
        projectName: "website",
        folder: URL(filePath: "/Users/robin/Projects/website", directoryHint: .isDirectory),
        previewFailure: "The folder is read-only."
    )
    .frame(width: 900, height: 600)
    .background(Color.boardBackground)
}
