import AppKit
import SwiftUI

/// Notice when no Git is installed on the Mac. The button opens Apple's installer dialog.
struct GitMissingNotice: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Git is not installed on this Mac.")
                Text("Boards work without it, but Bosun cannot commit, push or show the history.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Install…", action: Self.install)
                .help("Opens Apple’s installer for the Command Line Tools, which include Git")
        }
        .font(.callout)
    }

    private static func install() {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/xcode-select")
        process.arguments = ["--install"]
        try? process.run()
    }
}

#Preview {
    GitMissingNotice()
        .padding()
        .frame(width: 460)
}
