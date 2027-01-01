import SwiftUI

/// Redraws its content 30 times a second, for the small "Claude is working" animations.
/// Passes `nil` instead of a date when the content should stand still: with "Reduce Motion", and in an inactive window.
/// Bosun is often open in the background all day and must not use the processor there.
struct CalmTimeline<Content: View>: View {
    /// For previews: still or moving regardless of the system.
    var isStill: Bool?
    @ViewBuilder let content: (Date?) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        if isStill ?? (reduceMotion || !appearsActive) {
            content(nil)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { content($0.date) }
        }
    }
}

#Preview("Moving and still") {
    HStack(spacing: 24) {
        CalmTimeline(isStill: false) { date in Text(date?.timeIntervalSince1970 ?? 0, format: .number) }
        CalmTimeline(isStill: true) { date in Text(verbatim: date == nil ? "still" : "moving") }
    }
    .monospacedDigit()
    .padding()
}
