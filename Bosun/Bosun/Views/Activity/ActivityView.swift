import SwiftUI

/// Time range filter for the history.
nonisolated enum ActivityRange: String, CaseIterable, Identifiable, Sendable {
    case today, week, all

    var id: Self { self }

    var label: String {
        switch self {
        case .today: String(localized: "Today")
        case .week: String(localized: "7 days")
        case .all: String(localized: "All")
        }
    }

    func includes(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        switch self {
        case .today: calendar.isDate(date, inSameDayAs: now)
        case .week: now.timeIntervalSince(date) <= 7 * 24 * 60 * 60
        case .all: true
        }
    }

    static let storageKey = "activityRange"
}

/// "Activity" in the sidebar: all status changes from Git, newest first, grouped by day.
struct ActivityView: View {
    let projects: ProjectList
    /// Refreshes the history regularly while the view is open. Off in previews.
    var refreshes = true

    @AppStorage(ActivityRange.storageKey) private var range: ActivityRange = .week
    @State private var projectFilter: String?

    var body: some View {
        let changes = projects.activity(projectPath: projectFilter).filter { range.includes($0.date) }
        List {
            ForEach(days(changes), id: \.day) { group in
                Section(group.day.formatted(.dateTime.weekday(.wide).day().month(.wide))) {
                    ForEach(group.changes) { change in
                        Button {
                            projects.reveal(projectPath: change.projectPath, fileName: change.fileName)
                        } label: {
                            ActivityRow(change: change, projectName: showsProjectNames ? projectName(change) : nil, columns: columns(for: change))
                        }
                        .buttonStyle(.plain)
                        .help("Show Card")
                    }
                }
            }
        }
        .overlay {
            if changes.isEmpty {
                ContentUnavailableView(
                    "No Status Changes",
                    systemImage: "clock.arrow.circlepath",
                    description: Text(range == .all ? "There is nothing in the Git history yet." : "Nothing moved in the selected period.")
                )
            }
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            filters
        }
        .windowToolbar()
        .navigationTitle("Activity")
        .navigationSubtitle(changes.count == 1 ? "1 change" : "\(changes.count) changes")
        .task {
            guard refreshes else { return }
            // Commits do not change the backlog folder, so check here regularly. An unchanged `HEAD` costs almost nothing.
            while !Task.isCancelled {
                await projects.refreshHistories()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private var filters: some View {
        HStack {
            Picker("Period", selection: $range) {
                ForEach(ActivityRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()

            Picker("Project", selection: $projectFilter) {
                Text("All Projects").tag(String?.none)
                Divider()
                ForEach(projects.projects) { project in
                    Text(project.name).tag(String?.some(project.path))
                }
            }
            .fixedSize()
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private var showsProjectNames: Bool {
        projectFilter == nil && projects.projects.count > 1
    }

    private func projectName(_ change: StatusChange) -> String {
        projects.project(atPath: change.projectPath)?.name ?? ""
    }

    /// Columns (with colors) for "from" and "to", from the project's schema.
    private func columns(for change: StatusChange) -> (from: BoardSchema.Column?, to: BoardSchema.Column?) {
        let schema = projects.project(atPath: change.projectPath).flatMap { projects.store(for: $0)?.schema }
        func find(_ id: String?) -> BoardSchema.Column? {
            guard let id else { return nil }
            if id == BoardSchema.trashColumn.id { return BoardSchema.trashColumn }
            return schema?.columns.first { $0.id == id }
        }
        return (find(change.from), find(change.to))
    }

    private func days(_ changes: [StatusChange]) -> [(day: Date, changes: [StatusChange])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: changes) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }
}

/// One history row: time, author, ticket, from → to.
struct ActivityRow: View {
    let change: StatusChange
    var projectName: String?
    var columns: (from: BoardSchema.Column?, to: BoardSchema.Column?) = (nil, nil)
    /// The ticket detail shows the date instead of only the time, and omits ID and title.
    var compact = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(compact ? change.date.formatted(date: .numeric, time: .shortened) : change.date.formatted(date: .omitted, time: .shortened))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: compact ? 96 : 40, alignment: .leading)

            AuthorIcon(author: change.author)

            VStack(alignment: .leading, spacing: 3) {
                if !compact {
                    HStack(spacing: 6) {
                        Text(change.ticketID)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                        Text(change.title)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 4) {
                    if let fromTitle = change.fromTitle {
                        StatusChip(title: fromTitle, tint: columns.from?.tint ?? .gray)
                        Image(systemName: "arrow.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("new in")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    StatusChip(title: change.toTitle, tint: columns.to?.tint ?? .gray)
                    if let projectName, !projectName.isEmpty {
                        Text(projectName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 4)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, compact ? 1 : 3)
        .contentShape(Rectangle())
    }
}

private struct StatusChip: View {
    let title: String
    let tint: Color
    @Environment(\.columnStyle) private var columnStyle

    var body: some View {
        let color = columnStyle == .color ? tint : .gray
        Text(title)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(color.opacity(0.18), in: Capsule())
    }
}

/// Who made the change: Bosun, Claude or someone by hand.
struct AuthorIcon: View {
    let author: StatusChange.Author?

    var body: some View {
        Image(systemName: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .frame(width: 14)
            .help(label)
    }

    private var symbol: String {
        switch author {
        case .bosun: "rectangle.3.group"
        case .claude: "sparkles"
        case .hand, nil: "person.fill"
        }
    }

    private var color: Color {
        switch author {
        case .bosun: .brand
        case .claude: .orange
        case .hand, nil: .secondary
        }
    }

    private var label: String {
        switch author {
        case .bosun: String(localized: "Changed in Bosun")
        case .claude: String(localized: "Committed by Claude")
        case .hand, nil: String(localized: "Committed by hand")
        }
    }
}

#Preview("History") {
    ActivityView(projects: PreviewData.activityProjectList, refreshes: false)
        .frame(width: 800, height: 600)
}

#Preview("Empty, dark") {
    ActivityView(projects: PreviewData.projectList, refreshes: false)
        .frame(width: 800, height: 400)
        .preferredColorScheme(.dark)
}
