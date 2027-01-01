import SwiftUI

/// Notice in the top right when a status was changed from outside, e.g. by Claude.
/// Clicking a change jumps to the card.
struct ChangeToast: View {
    let alert: ChangeAlert
    /// Project name for a project path.
    var projectName: (String) -> String = { _ in "" }
    var onSelect: (StatusChange) -> Void = { _ in }
    var onDismiss: () -> Void = {}

    /// The notice shows no more rows; the rest appears below as "and N more".
    static let maxRows = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.tint)
                Text(heading)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Close", systemImage: "xmark", action: onDismiss)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }

            ForEach(alert.changes.prefix(Self.maxRows)) { change in
                Button { onSelect(change) } label: {
                    row(change)
                }
                .buttonStyle(.plain)
                .help("Show Card")
            }

            if alert.changes.count > Self.maxRows {
                Text("and \(alert.changes.count - Self.maxRows) more")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 340, alignment: .leading)
        // Neutral glass, color only in the icon.
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
    }

    private var heading: String {
        if alert.changes.count == 1, let change = alert.changes.first {
            let name = projectName(change.projectPath)
            return name.isEmpty ? String(localized: "Changed") : String(localized: "\(name) · changed")
        }
        return String(localized: "\(alert.changes.count) tickets changed")
    }

    private func row(_ change: StatusChange) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(change.summary)
                .font(.callout.monospacedDigit())
            Text(subtitle(change))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// With several changes the project precedes the title, because they can come from different projects.
    private func subtitle(_ change: StatusChange) -> String {
        let name = projectName(change.projectPath)
        return alert.changes.count == 1 || name.isEmpty ? change.title : "\(name) · \(change.title)"
    }
}

#Preview("One change") {
    ChangeToast(alert: PreviewData.changeAlert(count: 1), projectName: { _ in "acme-website" })
        .padding()
}

#Preview("Three changes") {
    ChangeToast(alert: PreviewData.changeAlert(count: 3), projectName: { _ in "acme-website" })
        .padding()
}

#Preview("Many changes, dark") {
    ChangeToast(alert: PreviewData.changeAlert(count: 8), projectName: { _ in "acme-website" })
        .padding()
        .preferredColorScheme(.dark)
}
