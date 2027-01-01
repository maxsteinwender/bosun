import SwiftUI

/// Feedback after a change, at the bottom of the window. Disappears on its own after a few seconds.
struct NoticeBanner: View {
    let notice: Notice
    /// Shown when `notice.offersUndo` applies and an action is passed.
    var onUndo: (() -> Void)?
    var onDismiss: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(notice.text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if notice.offersUndo, let onUndo {
                Button("Undo", action: onUndo)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Undo the last change (\(BosunShortcut.undo.label))")
            }
            Button("Close", systemImage: "xmark", action: onDismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 640)
        // Neutral glass, color only in the icon.
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
    }

    private var symbol: String {
        switch notice.kind {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch notice.kind {
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

#Preview("All kinds") {
    VStack(spacing: 12) {
        NoticeBanner(notice: PreviewData.successNotice, onUndo: {})
        NoticeBanner(notice: PreviewData.warningNotice)
        NoticeBanner(notice: Notice(kind: .error, text: "APP-44 · File changed but not committed (git commit: pre-commit hook failed). Please commit it yourself, otherwise /ticket is blocked."))
    }
    .padding()
    .frame(width: 700)
}
