import AppKit
import SwiftUI

/// A card on the board: ID, target, title, severity and hints like "Plan first".
struct TicketCardView: View {
    let ticket: Ticket
    var isSelected = false
    /// Bosun is writing this ticket right now.
    var isPending = false
    /// Claude is working on this ticket right now: glowing border and a hint at the top.
    var isClaudeWorking = false
    /// What the card is still waiting for (open or unknown), from the board. `nil`: everything in `blocked_by`.
    var pendingBlockers: [String]?
    /// Open tickets that wait for this card.
    var waiters: [String] = []
    /// Done or in the trash: no dependency chips.
    var isDone = false
    /// Pulled from the remote and not opened yet: "New" and a blue border.
    var isNewFromRemote = false
    /// Reports where the "Copy ID" button sits in the card (`.zero` when it is not visible).
    /// The card does not open the detail for clicks on it.
    var onCopyButtonFrame: (CGRect) -> Void = { _ in }
    /// For previews only: shows the hover state without the mouse over it.
    var previewHover = false

    @State private var isHovering = false
    @State private var didCopy = false
    /// Last measured frame of the copy button, even while it is invisible.
    @State private var copyButtonFrame: CGRect = .zero

    private var showsHover: Bool { isHovering || previewHover }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            topRow

            Text(ticket.title)
                .font(.callout)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if ticket.severity != nil || ticket.isPlanFirst || showsDependencies {
                // Wrap instead of truncating if severity, Plan first and two dependencies come together.
                FlowLayout(spacing: 6) {
                    SeverityBadge(severity: ticket.severity)
                    if ticket.isPlanFirst {
                        HintChip(text: String(localized: "Plan first"), symbol: "list.bullet.clipboard")
                            .help("mode: plan-first. Claude writes a plan first and builds after your approval.")
                    }
                    dependencyChips
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            // No border at rest, only when selected or hovered.
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(borderColor, lineWidth: isSelected ? 2 : isNewFromRemote ? 1.5 : 1)
        }
        // Hover with shadow only, no scaling: the enlarged card was clipped at the column edge.
        .shadow(color: .black.opacity(showsHover ? 0.14 : 0.06), radius: showsHover ? 8 : 1.5, y: showsHover ? 3 : 1)
        .overlay {
            if isClaudeWorking { ClaudeWorkingBorder() }
        }
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .opacity(isPending ? 0.55 : 1)
        .overlay(alignment: .bottomTrailing) {
            if isPending {
                ProgressView()
                    .controlSize(.small)
                    .padding(10)
            }
        }
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: showsHover)
        .animation(.default, value: isPending)
    }

    /// Coordinate space of the card in which button and click are compared. Set by `DraggableCardView`.
    nonisolated static let coordinateSpace = "ticketCard"

    /// A click at `location` should open the detail unless it is on the copy button.
    /// Some margin around the button, because a click can land just beside it.
    nonisolated static func opensDetail(tapAt location: CGPoint, copyButtonFrame: CGRect) -> Bool {
        copyButtonFrame.isEmpty || !copyButtonFrame.insetBy(dx: -4, dy: -4).contains(location)
    }

    private var pending: [String] { pendingBlockers ?? ticket.blockedBy }
    private var showsDependencies: Bool { !isDone && (!ticket.blockedBy.isEmpty || !waiters.isEmpty) }

    /// Waiting for … (orange), ready (green), N waiting.
    @ViewBuilder
    private var dependencyChips: some View {
        if !isDone {
            if !pending.isEmpty {
                HintChip(text: String(localized: "waiting for \(pending.joined(separator: ", "))"), symbol: "hourglass", tint: .orangeText)
                    .help("blocked_by: starts once \(pending.joined(separator: ", ")) is done.")
            } else if !ticket.blockedBy.isEmpty {
                HintChip(text: String(localized: "ready"), symbol: "checkmark", tint: .greenText)
                    .help("\(ticket.blockedBy.joined(separator: ", ")) is done. This ticket can start.")
            }
            if !waiters.isEmpty {
                HintChip(text: waiters.count == 1 ? String(localized: "1 waiting") : String(localized: "\(waiters.count) waiting"), symbol: "link")
                    .help(waiters.count == 1
                        ? "\(waiters.joined(separator: ", ")) is waiting for this ticket."
                        : "\(waiters.joined(separator: ", ")) are waiting for this ticket.")
            }
        }
    }

    private var borderColor: Color {
        if isSelected || isNewFromRemote { return .brand }
        return .primary.opacity(showsHover ? 0.12 : 0.04)
    }

    /// ID with copy button on hover, target and parse warning on the right.
    private var topRow: some View {
        HStack(spacing: 4) {
            Text(ticket.ticketID)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)

            // Always in the layout, only invisible when not hovering: the card height never changes this way.
            Button {
                Pasteboard.copy(ticket.ticketID)
                didCopy = true
            } label: {
                if didCopy {
                    Label("Copied", systemImage: "checkmark")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.green)
                } else {
                    Label("Copy ID", systemImage: "doc.on.doc")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            .font(.caption2)
            .frame(height: Self.topRowHeight)
            .help("Copy Ticket ID")
            .opacity(showsCopyButton ? 1 : 0)
            .allowsHitTesting(showsCopyButton)
            .accessibilityHidden(!showsCopyButton)
            .animation(.easeOut(duration: 0.12), value: showsCopyButton)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.coordinateSpace)) } action: { frame in
                copyButtonFrame = frame
                reportCopyButtonFrame()
            }
            .onChange(of: showsCopyButton) { reportCopyButtonFrame() }
            .task(id: didCopy) {
                guard didCopy else { return }
                try? await Task.sleep(for: .seconds(1.5))
                didCopy = false
            }

            Spacer(minLength: 6)

            if isNewFromRemote {
                NewFromRemoteBadge()
            }
            if ticket.parseWarning != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .font(.caption)
                    .help("The frontmatter is not valid YAML, Bosun read it with its fallback parser.")
            }
            if isClaudeWorking {
                // Container icon from the app icon and shimmer across the text.
                HStack(spacing: 4) {
                    ClaudeWorkingIcon(size: 18)
                    ShimmerText(text: String(localized: "Claude is working…"))
                        .font(.caption2.weight(.semibold))
                }
                .help("Claude is working on this ticket right now")
            } else if let target = ticket.target {
                Text(target)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        // Fixed height, as tall as the Claude icon: copy button and icon do not make the card grow.
        .frame(height: Self.topRowHeight)
    }

    /// Height of the top row with ID, copy button and target.
    static let topRowHeight: CGFloat = 18

    private var showsCopyButton: Bool { showsHover || didCopy }

    /// Only a visible button keeps clicks away from the detail.
    private func reportCopyButtonFrame() {
        onCopyButtonFrame(showsCopyButton ? copyButtonFrame : .zero)
    }
}

/// Slowly circling glowing border in the accent color: Claude is working on this card.
struct ClaudeWorkingBorder: View {
    var cornerRadius: CGFloat = 12
    /// Seconds per round. Calm, no blinking.
    var period: Double = 4

    var body: some View {
        CalmTimeline { date in
            let turn = date.map { $0.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period } ?? 0.125
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(
                    AngularGradient(
                        colors: [.brand, .brand.opacity(0.15), .brand.opacity(0.55), .brand],
                        center: .center,
                        angle: .degrees(turn * 360)
                    ),
                    lineWidth: 2
                )
        }
        .shadow(color: .brand.opacity(0.3), radius: 8)
        .allowsHitTesting(false)
    }
}

extension Color {
    /// Card surface: white in light mode, slightly lighter than the column background in dark mode so cards stand out.
    static let cardBackground = Color(nsColor: NSColor(name: "cardBackground") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.24, alpha: 1)
            : .white
    })
}

/// Small text chip on a card, e.g. "Plan first".
struct HintChip: View {
    let text: String
    let symbol: String
    /// Tinted, e.g. orange for "waiting for". `nil`: grey.
    var tint: Color?

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2)
            .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.map { AnyShapeStyle($0.opacity(0.14)) } ?? AnyShapeStyle(.quaternary.opacity(0.6)), in: Capsule())
    }
}

#Preview("Dependencies") {
    VStack(spacing: 12) {
        TicketCardView(ticket: PreviewData.blockedByOther, pendingBlockers: ["APP-52"])
        TicketCardView(ticket: PreviewData.blockedByOther, pendingBlockers: [])
        TicketCardView(ticket: PreviewData.normal, waiters: ["APP-60", "APP-61"])
        TicketCardView(ticket: PreviewData.blockedByOther, pendingBlockers: ["APP-52", "LIB-12"], waiters: ["APP-60"])
    }
    .frame(width: 280)
    .padding()
    .background(Color.boardBackground)
}

#Preview("Claude is working") {
    VStack(spacing: 12) {
        TicketCardView(ticket: PreviewData.longTitle, isClaudeWorking: true)
        TicketCardView(ticket: PreviewData.normal)
    }
    .frame(width: 280)
    .padding()
}

#Preview("New from remote") {
    VStack(spacing: 12) {
        TicketCardView(ticket: PreviewData.normal, isNewFromRemote: true)
        TicketCardView(ticket: PreviewData.longTitle, isNewFromRemote: true)
        TicketCardView(ticket: PreviewData.minimal)
    }
    .frame(width: 280)
    .padding()
    .background(Color.boardBackground)
}

#Preview("Normal") {
    TicketCardView(ticket: PreviewData.normal)
        .frame(width: 280)
        .padding()
}

#Preview("Long title, plan-first") {
    TicketCardView(ticket: PreviewData.longTitle)
        .frame(width: 280)
        .padding()
}

#Preview("Selected, all hints") {
    VStack {
        TicketCardView(ticket: PreviewData.withWarning, isSelected: true)
        TicketCardView(ticket: PreviewData.blockedByOther)
        TicketCardView(ticket: PreviewData.minimal)
    }
    .frame(width: 280)
    .padding()
}

#Preview("Saving") {
    TicketCardView(ticket: PreviewData.normal, isPending: true)
        .frame(width: 280)
        .padding()
}

#Preview("Hover") {
    VStack {
        TicketCardView(ticket: PreviewData.normal)
        TicketCardView(ticket: PreviewData.longTitle, previewHover: true)
    }
    .frame(width: 280)
    .padding()
}
