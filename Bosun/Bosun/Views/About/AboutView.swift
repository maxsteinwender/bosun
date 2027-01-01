import AppKit
import SwiftUI

/// Bosun › About Bosun: version, author, links and licenses.
struct AboutView: View {
    static let windowID = "about"

    @State private var showsAcknowledgements = false

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 112, height: 112)
                    .accessibilityHidden(true)
                Text(verbatim: "Bosun")
                    .font(.largeTitle.weight(.semibold))
                Text("All tickets on deck.")
                    .foregroundStyle(.secondary)
                Text(AppVersion.display())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }

            credits

            HStack(spacing: 16) {
                Button("Acknowledgements") { showsAcknowledgements = true }
                Link("Source Code", destination: AppInfo.repositoryURL)
            }
            .buttonStyle(.link)
            .font(.callout)

            Text("\(AppInfo.copyright) · MIT License")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 32)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .frame(width: 380)
        .sheet(isPresented: $showsAcknowledgements) { AcknowledgementsView() }
    }

    private var credits: some View {
        VStack(spacing: 10) {
            Text("Designed and built by")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(AppInfo.author)
                .font(.title3.weight(.semibold))
            Text("AI product builder and designer from Graz, Austria.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: AppInfo.websiteURL) {
                Label("maxsteinwender.com", systemImage: "arrow.up.right")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            // Area with white text: the stronger blue, in dark mode too.
            .tint(.accentFill)
            Text("Made with SwiftUI and Claude Code.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Licenses of the bundled third-party code.
struct AcknowledgementsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Bosun uses open-source software. Thank you to everyone who builds and maintains it.")
                    ForEach(AppInfo.acknowledgements) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Link(item.name, destination: item.url)
                                .font(.headline)
                            Text(item.license)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    Text("GitHub and GitLab are trademarks of their owners. Bosun is not affiliated with GitHub, GitLab or Anthropic.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .tint(.accentFill)
            }
            .padding()
        }
        .frame(width: 520, height: 440)
    }
}

#Preview("Info") {
    AboutView()
}

#Preview("Info, dark") {
    AboutView()
        .preferredColorScheme(.dark)
}

#Preview("Licenses") {
    AcknowledgementsView()
}
