import Foundation

/// The sample board from the welcome window: a small backlog to try things out, without a repo of your own.
/// These are ordinary files in `~/Library/Application Support/Bosun/`, with their own Git repo if Git is available.
nonisolated enum SampleBacklog {
    struct SampleTicket: Sendable {
        let number: Int
        let slug: String
        let title: String
        let status: String
        let severity: Severity
        var mode = "direct"
        var target = "Shop"
        var blockedBy: [Int] = []
        let problem: String
        let criteria: [String]
        var plan: String?

        var id: String { String(format: "%@-%02d", SampleBacklog.prefix, number) }
        var fileName: String { "\(id)-\(slug).md" }
    }

    static let prefix = "DEMO"

    /// `~/Library/Application Support/Bosun/Sample Project` (localized). The folder name is also the project name in
    /// the sidebar.
    static var defaultFolder: URL {
        URL.applicationSupportDirectory
            .appending(path: "Bosun", directoryHint: .isDirectory)
            .appending(path: String(localized: "Sample Project"), directoryHint: .isDirectory)
    }

    /// Creates the sample and returns the backlog folder. If it already exists, it stays as it is.
    static func create(in folder: URL = defaultFolder, bundle: Bundle = .main) throws -> URL {
        let backlog = folder.appending(path: "backlog", directoryHint: .isDirectory)
        guard !FileManager.default.fileExists(atPath: backlog.path(percentEncoded: false)) else { return backlog }

        // Build in a folder next to it first, then rename, so a half-finished sample is never left behind.
        let staging = folder.deletingLastPathComponent().appending(path: ".sample-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: staging) }
        let done = staging.appending(path: "backlog/done", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: done, withIntermediateDirectories: true)

        let setup = BacklogSetup(prefix: prefix, projectName: folder.lastPathComponent, targetsText: "Shop, Website")
        for file in BacklogSetup.files where file.path.hasPrefix("backlog/") {
            guard let content = setup.content(of: file, bundle: bundle) else { throw BacklogInstaller.InstallError.missingTemplate(file.resource) }
            try Data(content.utf8).write(to: staging.appending(path: file.path))
        }
        for ticket in tickets {
            let parent = ticket.status == "done" ? done : staging.appending(path: "backlog", directoryHint: .isDirectory)
            try Data(render(ticket).utf8).write(to: parent.appending(path: ticket.fileName))
        }
        try? FileManager.default.removeItem(at: folder)   // empty leftover without `backlog/`
        try FileManager.default.moveItem(at: staging, to: folder)
        initializeRepository(in: folder)
        return backlog
    }

    static func createInBackground() async throws -> URL {
        try await Blocking.runThrowing { try create() }
    }

    /// With Git the sample also shows commits and history. Without Git the board works just the same.
    private static func initializeRepository(in folder: URL) {
        guard GitClient.executableURL != nil, (try? GitClient.run(["init", "--quiet"], in: folder)) != nil else { return }
        // Someone who never set up Git has no name for commits. Then a placeholder applies, only here.
        if (try? GitClient.run(["config", "--get", "user.email"], in: folder)) == nil {
            _ = try? GitClient.run(["config", "user.name", "Bosun"], in: folder)
            _ = try? GitClient.run(["config", "user.email", "bosun@localhost"], in: folder)
        }
        _ = try? GitClient.run(["config", "commit.gpgsign", "false"], in: folder)
        _ = try? GitClient.run(["add", "--", "backlog"], in: folder)
        _ = try? GitClient.run(["commit", "--quiet", "-m", "Sample project"], in: folder)
    }

    static func render(_ ticket: SampleTicket) -> String {
        let blockedBy = ticket.blockedBy.map { String(format: "%@-%02d", prefix, $0) }.joined(separator: ", ")
        let criteria = ticket.criteria.map { "- [\(ticket.status == "done" ? "x" : " ")] \($0)" }.joined(separator: "\n")
        return """
            ---
            id: \(ticket.id)
            title: \(FrontmatterEditor.quoteIfNeeded(ticket.title))
            status: \(ticket.status)
            mode: \(ticket.mode)
            severity: \(ticket.severity.fileValue(.app))
            target: \(ticket.target)
            blocked_by: [\(blockedBy)]
            ---

            ## Problem
            \(ticket.problem)

            ## \(String(localized: "Acceptance Criteria"))
            \(criteria)

            ## Plan
            \(ticket.plan ?? String(localized: "_(empty)_"))

            """
    }

    static var tickets: [SampleTicket] {
        [
            SampleTicket(
                number: 1, slug: "drag-me", title: String(localized: "Drag this card to another column"),
                status: "open", severity: .high, target: "Bosun",
                problem: String(localized: "Every ticket is a Markdown file. When you move a card, Bosun changes one line in that file and commits it. Undo with ⌘Z."),
                criteria: [String(localized: "The card is in another column"), String(localized: "The file shows the new status")]
            ),
            SampleTicket(
                number: 2, slug: "payment-provider", title: String(localized: "Choose a payment provider"),
                status: "blocked", severity: .blocker,
                problem: String(localized: "The checkout needs a provider before anything else can be built. Someone has to decide."),
                criteria: [String(localized: "The provider and the reason are written in this ticket")]
            ),
            SampleTicket(
                number: 3, slug: "shipping-costs", title: String(localized: "Checkout: show shipping costs before the last step"),
                status: "open", severity: .high, blockedBy: [2],
                problem: String(localized: "Customers see the shipping costs only on the last page. Many leave there."),
                criteria: [String(localized: "The cart shows the shipping costs"), String(localized: "The total never changes on the last page")]
            ),
            SampleTicket(
                number: 4, slug: "design-tokens", title: String(localized: "Move colors into design tokens"),
                status: "in-progress", severity: .medium, target: "Website",
                problem: String(localized: "Colors are written directly into 40 components. A dark mode is impossible that way."),
                criteria: [String(localized: "No component contains a hex value")]
            ),
            SampleTicket(
                number: 5, slug: "dark-mode", title: String(localized: "Dark mode for the order page"),
                status: "open", severity: .low, target: "Website", blockedBy: [4],
                problem: String(localized: "The order page is bright white at night."),
                criteria: [String(localized: "The page follows the system setting")]
            ),
            SampleTicket(
                number: 6, slug: "search-suggestions", title: String(localized: "Search with suggestions"),
                status: "planned", severity: .medium, mode: "plan-first",
                problem: String(localized: "The search only finds exact product names."),
                criteria: [String(localized: "Suggestions appear after two letters")],
                plan: String(localized: "1. Build an index from product names and categories\n2. Show up to five suggestions below the field\n3. Test with slow connections")
            ),
            SampleTicket(
                number: 7, slug: "newsletter-addresses", title: String(localized: "Newsletter form rejects valid addresses"),
                status: "review", severity: .high, target: "Website",
                problem: String(localized: "Addresses with a plus sign are rejected."),
                criteria: [String(localized: "Addresses with a plus sign are accepted")]
            ),
            SampleTicket(
                number: 8, slug: "footer-links", title: String(localized: "Footer: update social links"),
                status: "review", severity: .low, target: "Website",
                problem: String(localized: "Two links in the footer lead nowhere."),
                criteria: [String(localized: "All links in the footer work")]
            ),
            SampleTicket(
                number: 9, slug: "product-photos", title: String(localized: "Compress product photos"),
                status: "done", severity: .medium,
                problem: String(localized: "The product list loads 12 MB of images."),
                criteria: [String(localized: "The product list loads less than 1 MB")]
            ),
            SampleTicket(
                number: 10, slug: "gift-cards", title: String(localized: "Gift cards"),
                status: "parked", severity: .idea,
                problem: String(localized: "An idea for later. Parked tickets stay out of the way."),
                criteria: [String(localized: "Decided whether we want this")]
            ),
        ]
    }
}
