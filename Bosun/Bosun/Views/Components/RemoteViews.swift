import SwiftUI

/// Mark for the remote provider: GitHub and GitLab their own, all others a neutral Git mark.
struct RemoteHostIcon: View {
    let host: RemoteHost

    var body: some View {
        switch host.provider {
        // Official marks as templates, they take the text color: GitHub from Primer Octicons (MIT), GitLab from Simple
        // Icons (CC0).
        case .github: mark(.gitHubMark)
        case .gitlab: mark(.gitLabMark)
        case .other, .local: Image(systemName: "arrow.triangle.branch")
        }
    }

    private func mark(_ resource: ImageResource) -> some View {
        Image(resource)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 13, height: 13)
    }
}

/// In the sidebar next to the project: ↓ with a number while something is waiting on the remote,
/// a faded cloud when it is unreachable.
struct RemoteIndicator: View {
    let state: RemoteState
    let place: String
    var lastCheck: Date?

    var body: some View {
        if case .unreachable(let reason, let needsSignIn) = state {
            Image(systemName: "icloud.slash")
                .foregroundStyle(.tertiary)
                .help(needsSignIn
                    ? "Sync with \(place) failed: not signed in. \(lastCheckText)"
                    : "\(place) not reachable (\(reason)). \(lastCheckText)")
        } else if let waiting = state.waiting {
            HStack(spacing: 1) {
                Image(systemName: "arrow.down")
                Text(waiting.badgeCount, format: .number)
                    .monospacedDigit()
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(isWarning ? AnyShapeStyle(.orange) : AnyShapeStyle(Color.brand))
            .help(help(for: waiting))
        }
    }

    private var isWarning: Bool {
        if case .incoming = state { return false }
        return true
    }

    private var lastCheckText: String {
        guard let lastCheck else { return String(localized: "Not synced yet.") }
        return String(localized: "Last synced \(lastCheck.formatted(.relative(presentation: .named))).")
    }

    private func help(for waiting: RemoteStatus) -> String {
        let what = String(localized: "\(waiting.summary) on \(place).")
        return switch state {
        case .incoming: String(localized: "\(what) Right-click or use the board to update.")
        case .blocked: String(localized: "\(what) Local changes are in the way.")
        case .diverged: String(localized: "\(what) There are new commits here too.")
        default: String(localized: "\(what) The update did not work.")
        }
    }
}

/// Notice above the board (including the special cases): text, reason and button.
/// Same shape as the notice for hidden columns.
struct RemoteBanner: View {
    /// What the notice says. A model of its own, so every state can be tested without UI.
    struct Content: Equatable {
        var symbol: String
        var isWarning: Bool
        var title: String
        var detail: String?
        var button: String?

        /// `nil`: there is no notice in this state (up to date, unknown, or only offline: the sidebar shows that).
        init?(state: RemoteState, place: String, autoPull: Bool) {
            let retry = String(localized: "Try Again")
            switch state {
            case .unknown, .upToDate, .unreachable(_, needsSignIn: false):
                return nil
            case .incoming(let status):
                self.init(
                    symbol: "tray.and.arrow.down", isWarning: false,
                    title: String(localized: "\(status.summary) on \(place)"),
                    detail: !status.incomingOnlyBacklog ? String(localized: "Code is coming along too, so Bosun does not pull on its own.")
                        : autoPull ? nil : String(localized: "Automatic pulling is turned off in the settings."),
                    button: String(localized: "Update")
                )
            case .blocked(let paths, _):
                let names = paths.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
                self.init(
                    symbol: "exclamationmark.triangle.fill", isWarning: true,
                    title: String(localized: "Cannot update right now"),
                    detail: paths.count == 1
                        ? String(localized: "\(names) is changed here and not committed yet. Commit it first, then try again.")
                        : String(localized: "\(names) are changed here and not committed yet. Commit them first, then try again."),
                    button: retry
                )
            case .updateFailed(let reason, _):
                self.init(
                    symbol: "exclamationmark.triangle.fill", isWarning: true,
                    title: String(localized: "The update did not work"), detail: String(localized: "Git says: \(reason)"), button: retry
                )
            case .diverged(let problem, _):
                let detail = switch problem {
                case .foreignLocalCommits:
                    String(localized: "Bosun does not merge them itself because other commits are waiting here too. Please run `git pull` in the terminal.")
                case .uncommittedChanges:
                    String(localized: "Bosun merges them as soon as the changes here are committed.")
                case .conflict:
                    String(localized: "There was a conflict while merging. Bosun stopped and changed nothing. Please run `git pull` in the terminal.")
                }
                self.init(
                    symbol: "exclamationmark.triangle.fill", isWarning: true,
                    title: String(localized: "There are new commits both here and on \(place)"), detail: detail,
                    button: problem == .uncommittedChanges ? retry : nil
                )
            case .unreachable(_, needsSignIn: true):
                self.init(
                    symbol: "exclamationmark.triangle.fill", isWarning: true,
                    title: String(localized: "Sync with \(place) failed: not signed in"),
                    detail: String(localized: "Run `git fetch` once in the terminal inside the repo, then it works here too."),
                    button: retry
                )
            }
        }

        init(symbol: String, isWarning: Bool, title: String, detail: String?, button: String?) {
            self.symbol = symbol
            self.isWarning = isWarning
            self.title = title
            self.detail = detail
            self.button = button
        }
    }

    let content: Content
    var isUpdating = false
    var onButton: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: content.symbol)
                .foregroundStyle(content.isWarning ? AnyShapeStyle(.orange) : AnyShapeStyle(Color.brand))
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title)
                    .font(.callout.weight(.semibold))
                if let detail = content.detail {
                    // Markdown so that `git pull` appears as code.
                    Text(LocalizedStringKey(detail))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let button = content.button {
                if isUpdating {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button(button, action: onButton)
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color.brand)
                        .font(.callout.weight(.medium))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// "New" on cards that Bosun pulled from the remote. Disappears on opening.
struct NewFromRemoteBadge: View {
    var body: some View {
        Text("New")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.brand)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.brand.opacity(0.13), in: Capsule())
            .help("Pulled from the remote. Disappears once you open the ticket.")
    }
}

#Preview("Notices above the board") {
    let place = "GitHub"
    let states: [RemoteState] = [
        .incoming(PreviewData.remoteStatus()),
        .incoming(PreviewData.remoteStatus(withCode: false, added: 1)),
        .blocked(paths: ["backlog/MKT-09-faq-processing-fee.md"], status: PreviewData.remoteStatus()),
        .updateFailed(reason: "Not possible to fast-forward, aborting.", status: PreviewData.remoteStatus()),
        .diverged(.foreignLocalCommits, status: PreviewData.remoteStatus()),
        .diverged(.uncommittedChanges, status: PreviewData.remoteStatus()),
        .unreachable(reason: "Permission denied (publickey).", needsSignIn: true),
    ]
    VStack(spacing: 10) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
            if let content = RemoteBanner.Content(state: state, place: place, autoPull: true) {
                RemoteBanner(content: content)
            }
        }
        if let content = RemoteBanner.Content(state: .incoming(PreviewData.remoteStatus(withCode: false)), place: place, autoPull: true) {
            RemoteBanner(content: content, isUpdating: true)
        }
    }
    .frame(width: 720)
    .padding()
}

#Preview("Sidebar, marks") {
    VStack(alignment: .leading, spacing: 12) {
        RemoteIndicator(state: .incoming(PreviewData.remoteStatus()), place: "GitHub")
        RemoteIndicator(state: .incoming(PreviewData.remoteStatus(added: 12)), place: "GitHub")
        RemoteIndicator(state: .blocked(paths: ["backlog/MKT-09.md"], status: PreviewData.remoteStatus()), place: "GitHub")
        RemoteIndicator(state: .unreachable(reason: "Could not resolve host", needsSignIn: false), place: "GitHub", lastCheck: .now.addingTimeInterval(-7200))
        RemoteIndicator(state: .upToDate, place: "GitHub")
        HStack {
            if let github = PreviewData.github { RemoteHostIcon(host: github) }
            if let gitlab = PreviewData.gitlab { RemoteHostIcon(host: gitlab) }
            NewFromRemoteBadge()
        }
    }
    .padding()
}
