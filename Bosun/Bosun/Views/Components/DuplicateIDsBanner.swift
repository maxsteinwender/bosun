import SwiftUI

/// Notice bar above the board when a ticket ID occurs more than once. Same shape as
/// "File not readable": Bosun shows both cards, the user decides which one to rename.
struct DuplicateIDsBanner: View {
    let duplicates: [DuplicateTicketID]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(duplicates) { duplicate in
                Label(duplicate.message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.callout)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .help("Two tools assigned the same number. Rename one of the files and change the ID in its frontmatter.")
    }
}

#Preview("One duplicate ID") {
    DuplicateIDsBanner(duplicates: [
        DuplicateTicketID(ticketID: "MKT-12", fileNames: ["MKT-12-newsletter-footer.md", "MKT-12-team-portraits.md"]),
    ])
    .frame(width: 600)
    .padding()
}

#Preview("Several, dark") {
    DuplicateIDsBanner(duplicates: [
        DuplicateTicketID(ticketID: "APP-60", fileNames: ["APP-60-a.md", "APP-60-b.md", "APP-60-c.md"]),
        DuplicateTicketID(ticketID: "MKT-12", fileNames: ["MKT-12-newsletter-footer.md", "MKT-12-team-portraits.md"]),
    ])
    .frame(width: 600)
    .padding()
    .preferredColorScheme(.dark)
}
