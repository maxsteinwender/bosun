import AppKit
import SwiftUI

/// The icon for "Claude is working…": the hull from the app icon, onto which three containers
/// are loaded one after another and cleared again. Standing still, it is fully loaded (see `CalmTimeline`).
struct ClaudeWorkingIcon: View {
    var size: CGFloat = 18
    /// For previews: always still. `nil`: depends on the system and the window.
    var isStill: Bool?

    /// Seconds for one load and clear cycle.
    static let period: Double = 2.4
    /// Offset between the containers.
    static let stagger: Double = 0.2

    var body: some View {
        CalmTimeline(isStill: isStill) { date in
            drawing(scales: (0..<3).map { index in
                date.map { Self.crateScale(at: $0.timeIntervalSinceReferenceDate, index: index) } ?? 1
            })
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Drawn on a 24×24 grid like the sketch, scaled to `size`.
    private func drawing(scales: [Double]) -> some View {
        Canvas { context, canvasSize in
            let unit = canvasSize.width / 24
            func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
                CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit)
            }
            // Containers: grow from bottom (loading deck) to top.
            let crates = [rect(4, 9, 4.5, 5), rect(9.75, 6.5, 4.5, 7.5), rect(15.5, 9, 4.5, 5)]
            for (crate, scale) in zip(crates, scales) where scale > 0.01 {
                let height = crate.height * scale
                let grown = CGRect(x: crate.minX, y: crate.maxY - height, width: crate.width, height: height)
                context.opacity = scale
                context.fill(Path(roundedRect: grown, cornerRadius: min(1.2 * unit, height / 2)), with: .color(.crate))
            }
            context.opacity = 1
            var hull = Path()
            hull.move(to: CGPoint(x: 2 * unit, y: 15 * unit))
            hull.addLine(to: CGPoint(x: 22 * unit, y: 15 * unit))
            hull.addLine(to: CGPoint(x: 19.8 * unit, y: 20.2 * unit))
            hull.addQuadCurve(to: CGPoint(x: 18.4 * unit, y: 21 * unit), control: CGPoint(x: 19.5 * unit, y: 21 * unit))
            hull.addLine(to: CGPoint(x: 5.6 * unit, y: 21 * unit))
            hull.addQuadCurve(to: CGPoint(x: 4.2 * unit, y: 20.2 * unit), control: CGPoint(x: 4.5 * unit, y: 21 * unit))
            hull.closeSubpath()
            context.fill(hull, with: .color(.brand))
        }
    }

    /// Height of a container (0 to 1) at `time`: briefly empty, grow, hold, shrink, empty.
    static func crateScale(at time: Double, index: Int) -> Double {
        let shifted = time - Double(index) * stagger
        let phase = (shifted.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period) / period
        func ease(_ value: Double) -> Double { value * value * (3 - 2 * value) }
        switch phase {
        case ..<0.08: return 0
        case ..<0.28: return ease((phase - 0.08) / 0.2)
        case ..<0.78: return 1
        case ..<0.92: return 1 - ease((phase - 0.78) / 0.14)
        default: return 0
        }
    }
}

/// Text with a light streak running over it every few seconds, like text being written.
struct ShimmerText: View {
    let text: String
    var color: Color = .brand
    /// Seconds per pass including the pause.
    var period: Double = 2.6
    /// For previews: always still. `nil`: depends on the system and the window.
    var isStill: Bool?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        CalmTimeline(isStill: isStill) { date in
            if let date {
                Text(text).foregroundStyle(gradient(at: Self.position(at: date, period: period)))
            } else {
                Text(text).foregroundStyle(color)
            }
        }
    }

    /// Light streak at `position` (0 left, 1 right), full color outside of it.
    private func gradient(at position: Double) -> LinearGradient {
        let highlight = colorScheme == .dark ? Color.white : Color.white.opacity(0.85)
        let width = 0.18
        let stops: [Gradient.Stop] = [
            .init(color: color, location: 0),
            .init(color: color, location: min(max(position - width, 0), 1)),
            .init(color: highlight, location: min(max(position, 0), 1)),
            .init(color: color, location: min(max(position + width, 0), 1)),
            .init(color: color, location: 1),
        ]
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }

    /// The streak runs from far left to far right in 60 % of the time, then pauses.
    static func position(at date: Date, period: Double) -> Double {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let sweep = min(phase / 0.6, 1)
        return -0.3 + sweep * 1.6
    }
}

extension Color {
    /// Containers in the icon: dark navy as in the app icon, light in dark mode so they stand out.
    static let crate = Color(nsColor: NSColor(name: "crate") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.91, green: 0.91, blue: 0.94, alpha: 1)
            : NSColor(red: 0.114, green: 0.106, blue: 0.227, alpha: 1)
    })
}

#Preview("Icon and shimmer") {
    VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 4) {
            ClaudeWorkingIcon(size: 18)
            ShimmerText(text: "Claude is working…")
                .font(.caption2.weight(.semibold))
        }
        HStack(spacing: 12) {
            ClaudeWorkingIcon(size: 18, isStill: true)
            ClaudeWorkingIcon(size: 48, isStill: true)
        }
    }
    .padding()
}

#Preview("Reduced motion, dark") {
    HStack(spacing: 4) {
        ClaudeWorkingIcon(size: 18, isStill: true)
        ShimmerText(text: "Claude is working…", isStill: true)
            .font(.caption2.weight(.semibold))
    }
    .padding()
    .preferredColorScheme(.dark)
}
