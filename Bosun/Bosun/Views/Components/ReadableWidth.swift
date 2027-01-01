import SwiftUI

/// Pages like Settings and Help: content at most `maxWidth` wide and centered, but the scroll area
/// spans the full width. This puts the scroll bar at the window edge instead of right next to the content.
/// The margin goes into the scroll area as `contentMargins` instead of making the whole view narrow.
private struct ReadableWidth: ViewModifier {
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            content
                .contentMargins(.horizontal, max(0, (proxy.size.width - maxWidth) / 2), for: .scrollContent)
        }
    }
}

extension View {
    /// Readable width for pages with `Form` or `ScrollView`, scroll bar at the window edge.
    func readableWidth(_ maxWidth: CGFloat = 640) -> some View {
        modifier(ReadableWidth(maxWidth: maxWidth))
    }
}
