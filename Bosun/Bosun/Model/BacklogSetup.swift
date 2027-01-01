import Foundation

/// What Bosun asks for when setting up a new backlog, and the files that result from it.
nonisolated struct BacklogSetup: Equatable, Sendable {
    var prefix = ""
    var projectName = ""
    /// Targets as comma-separated text, e.g. "App, Repo".
    var targetsText = "App, Repo"
    /// Who makes the decisions in the project. Goes into the rules in the README.
    var owner = MacUser.firstName
    var date = Date.now

    /// One file of the template: where it goes in the repo and which app resource it comes from.
    struct File: Equatable, Sendable, Identifiable {
        /// Path relative to the repo, e.g. `backlog/README.md`.
        let path: String
        /// Name of the file under `Templates/` in the app bundle.
        let resource: String
        var id: String { path }
    }

    static let files: [File] = [
        File(path: "backlog/README.md", resource: "template-backlog-README.md"),
        File(path: "backlog/board.yml", resource: "template-backlog-board.yml"),
        File(path: ".claude/commands/ticket.md", resource: "template-command-ticket.md"),
        File(path: ".claude/commands/ticket-new.md", resource: "template-command-ticket-new.md"),
        File(path: ".claude/commands/backlog.md", resource: "template-command-backlog.md"),
    ]

    /// Suggestion based on the folder name.
    init(folder: URL?) {
        guard let folder else { return }
        let name = folder.lastPathComponent
        projectName = name
        prefix = Self.suggestedPrefix(for: name)
    }

    init(
        prefix: String, projectName: String, targetsText: String = "App, Repo",
        owner: String = MacUser.firstName, date: Date = .now
    ) {
        self.prefix = prefix
        self.projectName = projectName
        self.targetsText = targetsText
        self.owner = owner
        self.date = date
    }

    var targets: [String] {
        var seen = Set<String>()
        return targetsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// What is still missing. Empty means all good.
    var problems: [String] {
        var problems: [String] = []
        if !NewTicketDraft.isValidPrefix(prefix) { problems.append(String(localized: "Prefix: 1–6 uppercase letters (A–Z)")) }
        if projectName.trimmingCharacters(in: .whitespaces).isEmpty { problems.append(String(localized: "Project name is missing")) }
        if targets.isEmpty { problems.append(String(localized: "At least one target")) }
        return problems
    }

    /// Several words ("acme-website") → initials ("ML"), one word ("bosun") → the first three letters ("BOS").
    static func suggestedPrefix(for name: String) -> String {
        let words = NewTicketDraft.slug(from: name.replacingOccurrences(of: "_", with: " "))
            .split(separator: "-")
            .map { String($0.filter(\.isLetter)) }
            .filter { !$0.isEmpty }
        let prefix = words.count > 1 ? String(words.prefix(4).compactMap(\.first)) : String(words.first?.prefix(3) ?? "")
        return prefix.uppercased()
    }

    /// The values for the `{{…}}` placeholders in the templates.
    var placeholders: [String: String] {
        [
            "PREFIX": prefix,
            "PROJECT": projectName.trimmingCharacters(in: .whitespacesAndNewlines),
            "DATE": AppLanguage.current.fileDate(date),
            "OWNER": owner,
            "TARGET_LIST": targets.map { "- `\($0)`" }.joined(separator: "\n"),
            "TARGET_VALUES": targets.map { "`\($0)`" }.joined(separator: " · "),
            "FIRST_TARGET": targets.first ?? "",
        ]
    }

    /// Fills in the values. Unknown placeholders are left in place so that tests can find them.
    func render(_ template: String) -> String {
        placeholders.reduce(template) { text, entry in
            text.replacingOccurrences(of: "{{\(entry.key)}}", with: entry.value)
        }
    }

    /// Contents of a template from the app bundle, with the values filled in.
    func content(of file: File, bundle: Bundle = .main) -> String? {
        let name = (file.resource as NSString).deletingPathExtension
        let ext = (file.resource as NSString).pathExtension
        guard let url = bundle.url(forResource: name, withExtension: ext),
              let template = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return render(template)
    }

    /// Prompt for Claude Code: creates the same files without overwriting existing ones.
    /// The files are wrapped in `~~~~` because they contain ``` blocks themselves.
    func installPrompt(bundle: Bundle = .main) -> String {
        var parts = [
            String(localized: """
            Set up a file-based backlog in the Bosun format in this repo: prefix `\(prefix)-`, \
            project “\(placeholders["PROJECT"] ?? "")”, targets \(targets.joined(separator: ", ")).

            Create the following files exactly as they are. If one of them already exists, leave it unchanged and tell me \
            which. The folders `backlog/done/` and `backlog/trash/` appear later on their own. Then commit exactly these files by path \
            (never `git add -A`) with the message “Backlog set up” and push if there is a remote.
            """),
        ]
        for file in Self.files {
            guard let content = content(of: file, bundle: bundle) else { continue }
            parts.append("**`\(file.path)`**\n\n~~~~\n\(content.hasSuffix("\n") ? content : content + "\n")~~~~")
        }
        return parts.joined(separator: "\n\n")
    }
}
