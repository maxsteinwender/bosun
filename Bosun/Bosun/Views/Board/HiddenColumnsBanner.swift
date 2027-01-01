import SwiftUI

/// Notice above the board when columns are hidden. Tickets in them are not lost,
/// one click shows all columns again.
struct HiddenColumnsBanner: View {
    let ticketCount: Int
    let columnCount: Int
    var onShowAll: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Label(text, systemImage: "eye.slash")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Show All", action: onShowAll)
                .buttonStyle(.borderless)
                .foregroundStyle(Color.brand)
                .font(.callout.weight(.medium))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var text: String {
        let columns = columnCount == 1 ? String(localized: "1 column hidden") : String(localized: "\(columnCount) columns hidden")
        switch ticketCount {
        case 0: return columns
        case 1: return String(localized: "\(columns) with 1 ticket")
        default: return String(localized: "\(columns) with \(ticketCount) tickets")
        }
    }
}

#Preview("With tickets") {
    HiddenColumnsBanner(ticketCount: 3, columnCount: 1)
        .frame(width: 600)
        .padding()
}

#Preview("Empty, dark") {
    HiddenColumnsBanner(ticketCount: 0, columnCount: 2)
        .frame(width: 600)
        .padding()
        .preferredColorScheme(.dark)
}
