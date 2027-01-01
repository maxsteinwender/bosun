import SwiftUI

/// Round close button for the side panel. Also responds to Esc.
struct CloseButton: View {
    var action: () -> Void

    var body: some View {
        Button("Close", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(.quaternary.opacity(0.6), in: Circle())
            .keyboardShortcut(.cancelAction)
            .help("Close sidebar (Esc)")
    }
}

#Preview {
    CloseButton {}
        .padding()
}
