import SwiftUI

/// Notice bar above the board: files Bosun could not turn into a ticket.
struct LoadIssuesBanner: View {
    let issues: [LoadIssue]
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(issues) { issue in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(issue.fileURL.lastPathComponent)
                            .font(.callout.monospaced())
                        Text(issue.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
        } label: {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .font(.callout)
        }
        .padding(10)
        .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private var title: String {
        issues.count == 1 ? String(localized: "1 file not readable") : String(localized: "\(issues.count) files not readable")
    }
}

#Preview("One file") {
    LoadIssuesBanner(issues: PreviewData.issues)
        .frame(width: 500)
        .padding()
}

#Preview("Several files") {
    LoadIssuesBanner(issues: PreviewData.issues + [
        LoadIssue(fileURL: PreviewData.backlogURL.appending(path: "broken.md"), message: "The file is not UTF-8 encoded."),
    ])
    .frame(width: 500)
    .padding()
}
