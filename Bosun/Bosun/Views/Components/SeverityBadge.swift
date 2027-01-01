import SwiftUI

/// Small colored chip for the severity.
struct SeverityBadge: View {
    let severity: Severity?
    /// In the header of the detail card as tall as the other pills there.
    var pillHeight: CGFloat?

    var body: some View {
        if let severity {
            // Tinted capsule: Blocker and High colored, the rest grey with a color dot.
            HStack(spacing: 4) {
                if !severity.isUrgent {
                    Circle()
                        .fill(severity.tint)
                        .frame(width: pillHeight == nil ? 6 : 7, height: pillHeight == nil ? 6 : 7)
                }
                Text(severity.label)
                    .font(pillHeight == nil ? .caption2.weight(.medium) : .caption.weight(.semibold))
                    .foregroundStyle(severity.isUrgent ? AnyShapeStyle(severity.tint) : AnyShapeStyle(.secondary))
            }
            .padding(.horizontal, pillHeight == nil ? 7 : 11)
            .padding(.vertical, pillHeight == nil ? 2 : 0)
            .frame(height: pillHeight)
            .background(severity.isUrgent ? AnyShapeStyle(severity.tint.opacity(0.15)) : AnyShapeStyle(.quaternary.opacity(0.6)), in: Capsule())
        }
    }
}

extension Severity {
    /// Blocker and High get a colored capsule so they stand out.
    var isUrgent: Bool { self == .blocker || self == .high }

    var tint: Color {
        switch self {
        case .blocker: .redText
        case .high: .orangeText
        case .medium: .yellow
        case .low: .gray
        case .idea: .purple
        }
    }
}

#Preview("All levels") {
    HStack {
        ForEach(Severity.allCases, id: \.self) { severity in
            SeverityBadge(severity: severity)
        }
        SeverityBadge(severity: nil)
        SeverityBadge(severity: .idea, pillHeight: 28)
    }
    .padding()
}
