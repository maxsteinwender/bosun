import CoreGraphics
import Foundation

/// Dummy tickets for Xcode previews. Never reads from the file system.
enum PreviewData {
    static let backlogURL = URL(filePath: "/Users/preview/Projects/acme/backlog")

    static func ticket(
        _ id: String,
        _ title: String,
        status: String = "open",
        severity: Severity? = .medium,
        mode: String? = "direct",
        target: String? = "shop.acme.com",
        blockedBy: [String] = [],
        warning: String? = nil,
        body: String = sampleBody,
        doneDaysAgo: Double? = nil
    ) -> Ticket {
        let folder = status == "done" ? backlogURL.appending(path: "done") : backlogURL
        return Ticket(
            ticketID: id,
            title: title,
            status: status,
            mode: mode,
            severity: severity,
            target: target,
            source: "Max, 14.10.2026, Chat",
            blockedBy: blockedBy,
            body: body,
            fileURL: folder.appending(path: "\(id)-preview.md"),
            isInDoneFolder: status == "done",
            fingerprint: FileFingerprint(modificationDate: .now, size: 0, sha256: ""),
            parseWarning: warning,
            doneDate: doneDaysAgo.map { Date.now.addingTimeInterval(-$0 * 24 * 60 * 60) },
            doneDateFromGit: doneDaysAgo != nil
        )
    }

    static let sampleBody = """
        ## Problem
        The FAQ on `/shipping` does not say whether **multiple addresses** are possible.

        ## Acceptance Criteria
        - [ ] New accordion question, all breakpoints
        - [x] Answer copied verbatim from the approval

        ## Out of Scope
        - Publishing
        """

    static let normal = ticket("APP-44", "Checkout – FAQ question about multiple shipping addresses", status: "blocked", severity: .low)

    static let longTitle = ticket(
        "APP-60",
        "Build the winter sale landing page (DE) in Framer from canvas draft V4, with worked example, FAQ and size chart",
        severity: .high,
        mode: "plan-first",
        target: "shop.acme.com (Rebrand)"
    )

    static let withWarning = ticket(
        "APP-49",
        "Footer: social media icons; keep closed FAQ answers in the HTML",
        status: "done",
        warning: TicketParser.fallbackWarning,
        doneDaysAgo: 1.2
    )

    static let blockedByOther = ticket("APP-53", "Home – founder quote in the team card", status: "review", severity: .low, blockedBy: ["APP-52"])

    static let minimal = ticket("ML-01", "Form test submissions", severity: nil, mode: nil, target: nil, body: "")

    static let tickets: [Ticket] = [
        normal,
        ticket("APP-59", "Google tracking loads before consent", status: "blocked", severity: .blocker),
        longTitle,
        ticket("LIB-13", "Switch navbar fill to the alpha token", severity: .low, target: "acme.com"),
        ticket("LIB-17", "Home \"What we do\": laptop inset on tablet", severity: .medium, target: "acme.com"),
        ticket("APP-24", "Winter campaign: concept", status: "planned", severity: .high, mode: "plan-first"),
        blockedByOther,
        ticket("APP-62", "SEO & meta docs are outdated", status: "review"),
        withWarning,
        ticket("DOC-12", "Footer social links", status: "done", severity: .low, target: "docs.acme.com", doneDaysAgo: 4),
        ticket("BIL-05", "Topline, eyebrow, form footer", status: "done", severity: .high, doneDaysAgo: 12),
        ticket("LIB-07", "FAQ answer about costs", status: "done", severity: .medium, target: "acme.com", doneDaysAgo: 26),
        ticket("PAY-02", "Form recipient and indexing", status: "done", severity: .high, doneDaysAgo: 40),
        ticket("VID-02", "Status with a typo", status: "reveiw", severity: .idea),
        ticket("BOS-01", "Create a new ticket in Bosun", status: "parked", severity: .high, mode: "plan-first", target: "Bosun"),
        trashed,
    ]

    static let trashed: Ticket = {
        var item = ticket("APP-07", "Old idea: video in the hero", status: "open", severity: .idea)
        item.isInTrash = true
        return item
    }()

    static let issues: [LoadIssue] = [
        LoadIssue(fileURL: backlogURL.appending(path: "note-without-frontmatter.md"), message: "No frontmatter found: the file does not start with a --- block."),
    ]

    static let successNotice = Notice(kind: .success, text: "APP-62 → Done · committed", offersUndo: true)
    static let warningNotice = Notice(kind: .warning, text: "APP-44 has changed in the meantime. Bosun reloaded it, please try again.")

    /// A dragged review card (APP-53), for previews of columns and the floating card.
    static func drag(phase: BoardDrag.Phase) -> BoardDrag {
        BoardDrag(
            ticket: blockedByOther,
            cardSize: CGSize(width: 264, height: 92),
            grabOffset: CGSize(width: 40, height: 20),
            originFrame: CGRect(x: 0, y: 0, width: 264, height: 92),
            location: CGPoint(x: 40, y: 20),
            targetColumnID: "done",
            phase: phase
        )
    }

    /// Separate settings for previews, so they do not depend on the real app.
    static var weekDefaults: UserDefaults {
        let defaults = UserDefaults(suiteName: "bosun.preview.week") ?? .standard
        defaults.set(DoneWindow.week.rawValue, forKey: DoneWindow.storageKey)
        return defaults
    }

    @MainActor static var store: BoardStore {
        BoardStore(backlogURL: backlogURL, tickets: tickets, issues: issues)
    }

    /// Three projects for the sidebar and main window. Only the first one has tickets.
    @MainActor static var projectList: ProjectList {
        let paths = [backlogURL.path(percentEncoded: false), "/Users/preview/Projects/bosun/backlog/", "/Users/preview/Projects/website/backlog/"]
        let projects = paths.map { Project(path: $0, lastOpened: .now) }
        var stores: [String: BoardStore] = [:]
        stores[paths[0]] = store
        stores[paths[1]] = BoardStore(backlogURL: URL(filePath: paths[1]), tickets: [ticket("BOS-02", "Projects", status: "review")])
        stores[paths[2]] = emptyStore
        return ProjectList(projects: projects, stores: stores, selectedPath: paths[0])
    }

    /// A banner with `count` status changes, the first of them with a long title.
    static func changeAlert(count: Int) -> ChangeAlert {
        let samples: [(String, String, String?, String, String)] = [
            ("APP-44", "Checkout – FAQ question about multiple shipping addresses", "In Progress", "Review", "review"),
            ("APP-60", "Build the winter sale landing page (DE) in Framer from canvas draft V4", "Open", "In Progress", "in-progress"),
            ("APP-63", "Legal notice – add commercial register number", nil, "Open", "open"),
        ]
        let changes = (0..<count).map { index in
            let sample = samples[index % samples.count]
            return StatusChange(
                projectPath: backlogURL.path(percentEncoded: false),
                ticketID: index < samples.count ? sample.0 : "APP-\(70 + index)",
                title: sample.1,
                fileName: "\(sample.0)-preview.md",
                from: sample.2 == nil ? nil : "open",
                fromTitle: sample.2,
                to: sample.4,
                toTitle: sample.3,
                date: .now
            )
        }
        return ChangeAlert(changes: changes, updated: .now)
    }

    /// Changes over two days, from all three authors.
    static var history: [StatusChange] {
        let samples: [(String, String, String?, String?, String, String, Double, StatusChange.Author)] = [
            ("APP-44", "Checkout – FAQ question about multiple shipping addresses", "in-progress", "In Progress", "review", "Review", 0.2, .claude),
            ("APP-62", "SEO & meta docs are outdated", "review", "Review", "done", "Done", 1, .bosun),
            ("APP-60", "Build the winter sale landing page (DE) in Framer from canvas draft V4, with worked example", "open", "Open", "in-progress", "In Progress", 3, .claude),
            ("APP-63", "Legal notice – add commercial register number", nil, nil, "open", "Open", 20, .hand),
            ("APP-07", "Old campaign", "open", "Open", BoardSchema.trashColumn.id, "Trash", 26, .bosun),
            ("APP-24", "Winter campaign: concept", "open", "Open", "planned", "Planned", 30, .claude),
        ]
        return samples.map { sample in
            StatusChange(
                ticketID: sample.0, title: sample.1, fileName: "\(sample.0)-preview.md",
                from: sample.2, fromTitle: sample.3, to: sample.4, toTitle: sample.5,
                date: .now.addingTimeInterval(-sample.6 * 60 * 60), author: sample.7, commit: "abc1234"
            )
        }
    }

    /// Project list whose first project has a history.
    @MainActor static var activityProjectList: ProjectList {
        let list = projectList
        list.projects.first.flatMap { list.store(for: $0) }?.previewHistory(history)
        return list
    }

    /// Two project folders with discovered repos and one project added by hand.
    @MainActor static var discoveredProjectList: ProjectList {
        let studio = "/Users/preview/Projects/studio-projects", client = "/Users/preview/Projects/client-projects"
        let projects = [
            Project(path: "\(studio)/acme-website/backlog", lastOpened: .now, origin: studio),
            Project(path: "\(studio)/bosun/backlog", lastOpened: .now, origin: studio),
            Project(path: "\(client)/customer-portal-relaunch-prototype-2026/docs/backlog", lastOpened: .distantPast, origin: client),
            Project(path: "/Users/preview/Playground/acme-copy/backlog", lastOpened: .now),
        ]
        var stores: [String: BoardStore] = [:]
        stores[projects[0].path] = store
        return ProjectList(projects: projects, stores: stores, selectedPath: projects[0].path, roots: [studio, client])
    }

    // MARK: Sync with the remote

    static let github = RemoteHost.parse("git@github.com:acme/acme-website.git")
    static let gitlab = RemoteHost.parse("git@gitlab.com:acme/internal/design-prototypes/customer-portal-relaunch-prototype-2026.git")

    /// Three new tickets on the remote, with or without code.
    static func remoteStatus(withCode: Bool = true, added: Int = 3) -> RemoteStatus {
        let samples = [("MKT-12", "Team page: grayscale portraits"), ("MKT-13", "Newsletter signup in the footer"), ("MKT-14", "Privacy policy: section on Matomo")]
        var status = RemoteStatus()
        status.behind = added + (withCode ? 1 : 0)
        status.backlogPrefix = "backlog/"
        status.incomingTickets = (0..<added).map { index in
            let sample = index < samples.count ? samples[index] : ("MKT-\(15 + index)", "Another ticket from the inbox")
            return RemoteStatus.IncomingTicket(fileName: "\(sample.0)-preview.md", ticketID: sample.0, title: sample.1, change: .added)
        }
        status.incomingPaths = status.incomingTickets.map { "backlog/\($0.fileName)" } + (withCode ? ["src/pages/team.astro"] : [])
        return status
    }

    /// Like `projectList`, plus a repo without a backlog, which is selected.
    @MainActor static var unsetProjectList: ProjectList {
        let list = projectList
        let path = "/Users/preview/Projects/client-portal"
        var projects = list.projects
        projects.append(Project(path: path, lastOpened: .now))
        var stores = Dictionary(uniqueKeysWithValues: list.projects.compactMap { project in list.store(for: project).map { (project.path, $0) } })
        stores[path] = BoardStore(backlogURL: URL(filePath: path, directoryHint: .isDirectory), tickets: [], needsSetup: true)
        return ProjectList(projects: projects, stores: stores, selectedPath: path)
    }

    /// Project list with every remote state in the sidebar: tickets waiting, unreachable, up to date.
    @MainActor static var remoteProjectList: ProjectList {
        let list = projectList
        let stores = list.projects.compactMap { list.store(for: $0) }
        stores[0].remoteHost = github
        stores[0].remoteState = .incoming(remoteStatus())
        stores[0].lastRemoteCheck = .now.addingTimeInterval(-180)
        stores[1].remoteHost = RemoteHost.parse("https://github.com/maxsteinwender/bosun.git")
        stores[1].remoteState = .unreachable(reason: "Could not resolve host: github.com", needsSignIn: false)
        stores[1].lastRemoteCheck = .now.addingTimeInterval(-7200)
        stores[2].remoteHost = gitlab
        stores[2].remoteState = .upToDate
        stores[2].lastRemoteCheck = .now.addingTimeInterval(-60)
        return list
    }

    /// numbered backlog: `docs/tickets/`, IDs without a prefix.
    static let numberedTicketsURL = URL(filePath: "/Users/preview/Projects/deck/docs/tickets")

    /// Template as in `docs/tickets/README.md` of some repos.
    static let numberedTemplate = TicketTemplate(
        fieldOrder: ["id", "title", "status", "severity", "owner", "reviewer", "repos"],
        sections: ["Why", "User Story", "Scope", "Out of Scope", "Acceptance Criteria", "Plan"]
            .map { TicketTemplate.Section(heading: $0, placeholder: nil) },
        fieldValues: ["reviewer": "open"],
        heading: "# {id}: {title}",
        listFieldNames: ["repos"]
    )

    @MainActor static var numberedStore: BoardStore {
        var first = ticket("001", "Brand Studio, layout round", status: "done")
        first.otherFields = ["owner": "Max", "reviewer": "Robin"]
        var second = ticket("002", "Swap the avatar logo", status: "open")
        second.otherFields = ["owner": "Robin", "reviewer": "open"]
        return BoardStore(backlogURL: numberedTicketsURL, tickets: [first, second], template: numberedTemplate)
    }

    /// Start page with a numbered backlog next to a classic backlog.
    @MainActor static var numberedProjectList: ProjectList {
        let paths = [numberedTicketsURL.path(percentEncoded: false), backlogURL.path(percentEncoded: false)]
        let projects = paths.map { Project(path: $0, lastOpened: .now) }
        return ProjectList(projects: projects, stores: [paths[0]: numberedStore, paths[1]: store], selectedPath: nil)
    }

    @MainActor static var emptyStore: BoardStore {
        BoardStore(backlogURL: backlogURL, tickets: [])
    }
}
