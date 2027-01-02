import SwiftUI

/// The ticket detail as a card: colored header in the status color, below it the tabs
/// Description · Plan · History. Only the severity can be changed here, the text is read-only.
struct TicketDetailView: View {
    let ticket: Ticket
    let schema: BoardSchema
    var isPending = false
    /// Status changes of this ticket from Git, newest first.
    var history: [StatusChange] = []
    /// `nil` means: only display the severity (e.g. in previews without a store).
    var onSetSeverity: ((Severity) -> Void)?
    /// Closes the card. `nil` hides the button (previews without a board).
    var onClose: (() -> Void)?
    /// What the ticket is waiting for. `nil`: from `blocked_by`, without state (previews without a board).
    var blockers: [Dependencies.Link]?
    /// Open tickets that wait for this one.
    var waiters: [Dependencies.Link] = []
    /// Repair frontmatter. `nil` hides the button.
    var onRepair: (() -> Void)?
    /// Clicking a dependency selects that card. `nil`: rows are not clickable.
    var onSelectTicket: ((Ticket) -> Void)?
    /// Start prompt for any agent. `nil` hides the button, e.g. for done tickets.
    var startPrompt: String?

    enum Tab: String, CaseIterable, Identifiable {
        case description, plan, history
        var id: Self { self }
    }

    @State private var tab: Tab = .description
    /// Briefly show "Copied" in the button instead of a notice at the bottom.
    @State private var didCopyPrompt = false
    @Environment(\.columnStyle) private var columnStyle

    private var column: BoardSchema.Column {
        ticket.isInTrash ? BoardSchema.trashColumn : schema.column(forStatus: ticket.status)
    }
    private var sections: TicketSections.Split { TicketSections.split(ticket.body) }
    private var headerTint: Color { columnStyle == .color ? column.tint : .secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            tabBar
            Divider()
            ScrollView {
                Group {
                    switch tab {
                    case .description: descriptionTab
                    case .plan: planTab
                    case .history: historyTab
                    }
                }
                .padding(.horizontal, Self.margin)
                .padding(.top, 24)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Side padding of header, tabs and content so everything lines up.
    static let margin: CGFloat = 28
    /// Shared height of all header pills: status, severity, copy prompt, close.
    static let pillHeight: CGFloat = 28

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                statusChip
                severityChip
                Spacer(minLength: 8)
                if let startPrompt {
                    copyPromptButton(startPrompt)
                }
                Text(ticket.ticketID)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let onClose {
                    CloseButton(action: onClose)
                }
            }
            Text(ticket.title)
                .font(.system(size: 22, weight: .bold))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 24)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(headerTint.opacity(0.14))
    }

    /// Copies the start prompt for a running agent session (copying beats opening a new session).
    private func copyPromptButton(_ prompt: String) -> some View {
        Button {
            Pasteboard.copy(prompt)
            withAnimation(.easeOut(duration: 0.15)) { didCopyPrompt = true }
        } label: {
            Label(didCopyPrompt ? "Copied" : "Copy Prompt", systemImage: didCopyPrompt ? "checkmark" : "doc.on.clipboard")
                .font(.caption.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .padding(.horizontal, 12)
                .frame(height: Self.pillHeight)
                .foregroundStyle(.white)
                .background(Color.accentFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .help("Copy “\(prompt)” to paste into your agent (\(BosunShortcut.copyStartPrompt.label))")
        .task(id: didCopyPrompt) {
            guard didCopyPrompt else { return }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.easeOut(duration: 0.2)) { didCopyPrompt = false }
        }
    }

    private var statusChip: some View {
        let title = column == BoardSchema.unknownColumn ? String(localized: "\(ticket.status) (unknown)") : column.title
        return Label(title, systemImage: column.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: Self.pillHeight)
            .background(headerTint, in: Capsule())
    }

    @ViewBuilder
    private var severityChip: some View {
        if let onSetSeverity {
            Menu {
                ForEach(Severity.allCases, id: \.self) { severity in
                    Button(severity.label) { onSetSeverity(severity) }
                }
            } label: {
                SeverityBadge(severity: ticket.severity ?? .medium, pillHeight: Self.pillHeight)
                    .opacity(ticket.severity == nil ? 0.5 : 1)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .disabled(isPending)
            .help("Change severity")
            if isPending { ProgressView().controlSize(.small) }
        } else {
            SeverityBadge(severity: ticket.severity, pillHeight: Self.pillHeight)
        }
    }

    /// Tabs as left-aligned text with an underline, aligned with the title (the centered
    /// segmented control looked untidy).
    private var tabBar: some View {
        HStack(spacing: 24) {
            tabButton(.description, String(localized: "Description"))
            tabButton(.plan, "Plan")
            tabButton(.history, String(localized: "History"), count: history.count)
            Spacer()
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 14)
    }

    /// `count` appears as a small pill next to the title; no entries, no pill.
    private func tabButton(_ value: Tab, _ title: String, count: Int = 0) -> some View {
        let isSelected = tab == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { tab = value }
        } label: {
            VStack(spacing: 9) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                    if count > 0 {
                        TabCountPill(count: count, isSelected: isSelected)
                    }
                }
                // The underline spans title and pill.
                Capsule()
                    .fill(isSelected ? Color.brand : .clear)
                    .frame(height: 2)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Tabs

    private var descriptionTab: some View {
        VStack(alignment: .leading, spacing: 24) {
            if ticket.isPlanFirst {
                hints
            }
            if !blockerLinks.isEmpty || !waiters.isEmpty {
                dependencies
            }
            if let warning = ticket.parseWarning {
                parseWarningBox(warning)
            }
            facts
            if sections.description.isEmpty {
                Text("No text below the frontmatter.")
                    .foregroundStyle(.tertiary)
            } else {
                MarkdownBodyView(markdown: sections.description)
                    .font(.callout)
            }
        }
    }

    @ViewBuilder
    private var planTab: some View {
        if let plan = sections.plan {
            MarkdownBodyView(markdown: plan)
                .font(.callout)
        } else {
            emptyState(ticket.isPlanFirst ? String(localized: "No plan yet. Claude writes it here before building.") : String(localized: "No plan and no result yet."), symbol: "list.bullet.clipboard")
        }
    }

    @ViewBuilder
    private var historyTab: some View {
        if history.isEmpty {
            emptyState(String(localized: "No status changes in Git yet."), symbol: "clock.arrow.circlepath")
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(history) { change in
                    ActivityRow(change: change, columns: (columnFor(change.from), columnFor(change.to)), compact: true)
                }
            }
        }
    }

    /// What applies before building: Plan first and dependencies, clearly visible at the top.
    private var hints: some View {
        VStack(alignment: .leading, spacing: 10) {
            if ticket.isPlanFirst {
                Label {
                    Text("**Plan first:** Claude writes a plan into the ticket first and builds after your approval.")
                } icon: {
                    Image(systemName: "list.bullet.clipboard")
                }
            }
        }
        .font(.callout)
        .lineSpacing(2)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.brand.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Notice about invalid YAML. If Bosun knows the cause, it names field and line and offers "Repair".
    private func parseWarningBox(_ warning: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 10) {
                if let repair = ticket.repair {
                    Text(repair.fields.count == 1
                         ? "The frontmatter is not valid YAML. Bosun read it line by line, the values are correct."
                         : "The frontmatter is not valid YAML (\(repair.fields.count) fields). Bosun read it line by line, the values are correct.")
                    ForEach(repair.fields, id: \.self) { field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Field **\(field.key)**: \(field.reason)")
                            // Show all of it, the cause is often far back in the line.
                            Text(field.line)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    if let onRepair {
                        HStack(spacing: 10) {
                            Button("Repair", action: onRepair)
                                .buttonStyle(.borderedProminent)
                                .tint(.accentFill)
                                .controlSize(.small)
                                .disabled(isPending)
                            Text(repair.fields.count == 1
                                 ? "Puts the value in quotes and commits."
                                 : "Puts the values in quotes and commits.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text(warning)
                }
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .font(.callout)
        .symbolRenderingMode(.multicolor)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private var blockerLinks: [Dependencies.Link] {
        blockers ?? ticket.blockedBy.map { Dependencies.Link(ticketID: $0, state: .open, ticket: nil) }
    }

    /// Waiting for … and Blocking …, one row per ticket. A click selects the card.
    private var dependencies: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !blockerLinks.isEmpty {
                dependencyGroup(
                    title: blockerLinks.contains { $0.state == .open || $0.state == .unknown } ? String(localized: "Waiting for") : String(localized: "Was waiting for, now ready"),
                    links: blockerLinks
                )
            }
            if !waiters.isEmpty {
                dependencyGroup(title: String(localized: "Blocking"), links: waiters)
            }
        }
    }

    private func dependencyGroup(title: String, links: [Dependencies.Link]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.4)
            VStack(spacing: 0) {
                ForEach(links) { link in
                    dependencyRow(link)
                    if link.id != links.last?.id { Divider().padding(.leading, 34) }
                }
            }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func dependencyRow(_ link: Dependencies.Link) -> some View {
        let column = link.ticket.map { $0.isInTrash ? BoardSchema.trashColumn : schema.column(forStatus: $0.status) }
        let isClosed = link.state == .done || link.state == .trashed
        return Button {
            if let target = link.ticket { onSelectTicket?(target) }
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(column.map { columnStyle == .color ? $0.tint : .secondary } ?? .secondary.opacity(0.4))
                    .frame(width: 8, height: 8)
                    .frame(width: 14)
                Text(link.ticketID)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                Text(link.ticket?.title ?? String(localized: "not in this backlog"))
                    .font(.callout)
                    .foregroundStyle(link.ticket == nil || isClosed ? .secondary : .primary)
                    .strikethrough(isClosed)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                if let column {
                    Text(link.state == .trashed ? String(localized: "Trash") : column.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if link.ticket != nil, onSelectTicket != nil {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(link.ticket == nil || onSelectTicket == nil)
        .help(link.ticket == nil ? "\(link.ticketID) does not exist in this backlog" : "Open \(link.ticketID)")
    }

    /// Target, mode, source, done date and file as small rows.
    private var facts: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 9) {
            fact("Target", ticket.target)
            fact("Mode", ticket.mode.map { $0 == "plan-first" ? String(localized: "Plan first") : $0 == "direct" ? String(localized: "Direct") : $0 })
            fact("Source", ticket.source)
            if let doneDate = ticket.doneDate {
                fact(String(localized: "Done"), "\(doneDate.formatted(date: .abbreviated, time: .shortened)) \(ticket.doneDateFromGit ? "(Git)" : String(localized: "(file)"))")
            }
            GridRow {
                Text("Ticket File").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                Text(ticket.fileURL.lastPathComponent)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .font(.callout)
    }

    @ViewBuilder
    private func fact(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            GridRow {
                Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                Text(value).textSelection(.enabled)
            }
        }
    }

    private func emptyState(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }

    private func columnFor(_ id: String?) -> BoardSchema.Column? {
        guard let id else { return nil }
        return id == BoardSchema.trashColumn.id ? BoardSchema.trashColumn : schema.columns.first { $0.id == id }
    }
}

/// Number next to a tab title, e.g. the count of status changes in the history.
/// Brand blue when selected, otherwise a subdued grey.
struct TabCountPill: View {
    let count: Int
    var isSelected = false

    var body: some View {
        Text(count, format: .number)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 6)
            .frame(minWidth: 18, minHeight: 18)
            .background(isSelected ? AnyShapeStyle(Color.brand.opacity(0.16)) : AnyShapeStyle(.quaternary.opacity(0.7)), in: Capsule())
    }
}

/// The floating glass card on the right above the board.
struct DetailCard<Content: View>: View {
    @ViewBuilder var content: Content

    /// Wider than before (460) so text and spacing have room.
    static var width: CGFloat { 540 }

    var body: some View {
        content
            .frame(width: Self.width)
            .frame(maxHeight: .infinity, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .readableGlass(in: RoundedRectangle(cornerRadius: 22))
            .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
    }
}

#Preview("Plan first, waiting") {
    var ticket = PreviewData.blockedByOther
    ticket.mode = "plan-first"
    return DetailCard {
        TicketDetailView(
            ticket: ticket, schema: .standard,
            history: PreviewData.history.filter { ["APP-44", "APP-62"].contains($0.ticketID) },
            onSetSeverity: { _ in }, onClose: {}, startPrompt: "Work on ticket APP-44 (backlog/APP-44-faq.md) following the rules in backlog/README.md."
        )
    }
    .padding(20)
    .frame(width: 600, height: 720)
    .background(Color.boardBackground)
}

#Preview("Dependencies") {
    let blocker = PreviewData.ticket("APP-52", "Shipping costs: create page", status: "in-progress")
    let done = PreviewData.ticket("APP-41", "Tidy up the FAQ structure", status: "done", doneDaysAgo: 3)
    let waiter = PreviewData.ticket("APP-60", "Retrocessions: landing page", status: "open")
    return DetailCard {
        TicketDetailView(
            ticket: PreviewData.blockedByOther, schema: .standard, onClose: {},
            blockers: [
                Dependencies.Link(ticketID: "APP-52", state: .open, ticket: blocker),
                Dependencies.Link(ticketID: "APP-41", state: .done, ticket: done),
                Dependencies.Link(ticketID: "LIB-99", state: .unknown, ticket: nil),
            ],
            waiters: [Dependencies.Link(ticketID: "APP-60", state: .open, ticket: waiter)],
            onSelectTicket: { _ in }
        )
    }
    .padding(20)
    .frame(width: 600, height: 720)
    .background(Color.boardBackground)
}

#Preview("Done with plan, dark") {
    let ticket = PreviewData.ticket(
        "APP-49", "Footer: social media icons and FAQ answers in the HTML", status: "done",
        body: "## Problem\nIcons are missing.\n\n## Plan\n1. Add icons\n2. Render the FAQ\n\n## Result\nBuilt and published.",
        doneDaysAgo: 1
    )
    return DetailCard {
        TicketDetailView(ticket: ticket, schema: .standard, onSetSeverity: { _ in }, onClose: {})
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
    .preferredColorScheme(.dark)
}

#Preview("Long title, with warning") {
    DetailCard {
        TicketDetailView(ticket: PreviewData.withWarning, schema: .standard, onClose: {})
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
}

#Preview("Saving") {
    DetailCard {
        TicketDetailView(ticket: PreviewData.normal, schema: .standard, isPending: true, onSetSeverity: { _ in })
    }
    .padding(20)
    .frame(width: 600, height: 560)
    .background(Color.boardBackground)
}

#Preview("Count pill, selected and not") {
    HStack(spacing: 24) {
        HStack(spacing: 6) { Text("History").font(.callout.weight(.semibold)); TabCountPill(count: 3, isSelected: true) }
        HStack(spacing: 6) { Text("History").font(.callout).foregroundStyle(.secondary); TabCountPill(count: 12) }
    }
    .padding(24)
}

#Preview("Warning, repairable") {
    var ticket = PreviewData.withWarning
    ticket.repair = FrontmatterRepair(fields: [FrontmatterRepair.Field(
        key: "source",
        value: "Board “Website”, card “Newsfeed: filter by topic” (Medium); Robin, 20.10.2026",
        line: "source: Board “Website”, card “Newsfeed: filter by topic” (Medium); Robin, 20.10.2026",
        reason: "colon followed by a space in the value"
    )])
    return DetailCard {
        TicketDetailView(ticket: ticket, schema: .standard, onClose: {}, onRepair: {})
    }
    .padding(20)
    .frame(width: 600, height: 640)
    .background(Color.boardBackground)
}

