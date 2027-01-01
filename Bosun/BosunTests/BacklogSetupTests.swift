import Foundation
import Testing
@testable import Bosun

/// Set up a backlog: templates, install prompt, creating without overwriting, commit of only these files.
@MainActor
struct BacklogSetupTests {
    private let setup = BacklogSetup(
        prefix: "MST", projectName: "Mein Projekt", targetsText: "App, Website, App ,",
        date: Date(timeIntervalSince1970: 1_792_144_800)   // 2026-10-16, 12:00
    )

    @Test func suggestsPrefixAndValidates() {
        #expect(BacklogSetup.suggestedPrefix(for: "acme-website") == "AW")
        #expect(BacklogSetup.suggestedPrefix(for: "bosun") == "BOS")
        #expect(BacklogSetup.suggestedPrefix(for: "mac-os-kanban-app") == "MOKA")
        #expect(BacklogSetup.suggestedPrefix(for: "Über_Uns 2026") == "UU")
        #expect(setup.targets == ["App", "Website"])
        #expect(setup.problems.isEmpty)
        #expect(!BacklogSetup(prefix: "mst", projectName: "x").problems.isEmpty)
        #expect(!BacklogSetup(prefix: "MST", projectName: "x", targetsText: " , ").problems.isEmpty)
    }

    @Test func everyTemplateIsBundledAndFullyFilledIn() throws {
        for file in BacklogSetup.files {
            let content = try #require(setup.content(of: file), "Template missing from the bundle: \(file.resource)")
            #expect(!content.contains("{{"), "Placeholder left over in \(file.path)")
            #expect(content.contains("MST") || file.path.hasSuffix("board.yml"))
        }
        let readme = try #require(setup.content(of: BacklogSetup.files[0]))
        #expect(readme.contains("# Mein Projekt backlog"))
        #expect(readme.contains("- `App`\n- `Website`"))
        #expect(readme.contains("`App` · `Website`"))
        #expect(readme.contains("2026-10-16"))
    }

    @Test func readmeTemplateWorksForNewTicketsAndBoardFileParses() throws {
        let readme = try #require(setup.content(of: BacklogSetup.files[0]))
        let template = try #require(TicketTemplate.parse(readme: readme))
        #expect(template.fieldOrder == TicketTemplate.standard.fieldOrder)
        #expect(template.sections.map(\.heading) == ["Problem", "Acceptance criteria", "Out of scope", "Decision needed", "Plan", "Result"])
        #expect(template.sections.first { $0.heading == "Decision needed" }?.isOptional == true)

        let board = try #require(setup.content(of: BacklogSetup.files[1]))
        let schema = try BoardFile.parse(board, fallback: .standard)
        #expect(schema.columns.map(\.id) == ["blocked", "open", "planned", "in-progress", "review", "done", "parked"])
        #expect(schema.trashFolder == "trash")
    }

    @Test func installPromptContainsAllFiles() {
        let prompt = setup.installPrompt()
        #expect(prompt.contains("prefix `MST-`"))
        for file in BacklogSetup.files { #expect(prompt.contains("**`\(file.path)`**")) }
        #expect(prompt.components(separatedBy: "~~~~").count == BacklogSetup.files.count * 2 + 1)
        #expect(!prompt.contains("{{"))
    }

    @Test func installCreatesFilesKeepsExistingAndCommitsOnlyThem() throws {
        let repo = try TemporaryBacklog()
        func git(_ arguments: String...) throws -> String { try GitClient.run(arguments, in: repo.url) }
        _ = try git("init", "-q", "-b", "main")
        _ = try git("config", "user.name", "Bosun Test")
        _ = try git("config", "user.email", "bosun-test@example.invalid")
        _ = try git("config", "commit.gpgsign", "false")
        try repo.write("backlog/README.md", "# Eigene Regeln\n")
        _ = try git("add", "backlog/README.md")
        _ = try git("commit", "-q", "-m", "Initial")
        try repo.write("notizen.txt", "nicht committen")

        #expect(BacklogInstaller.existing(in: repo.url) == ["backlog/README.md"])
        let outcome = try BacklogInstaller.install(setup, in: repo.url)

        #expect(outcome.skipped == ["backlog/README.md"])
        #expect(Set(outcome.created) == Set(BacklogSetup.files.map(\.path)).subtracting(["backlog/README.md"]))
        #expect(try String(contentsOf: repo.url.appending(path: "backlog/README.md"), encoding: .utf8) == "# Eigene Regeln\n")
        guard case .committed = outcome.git else { Issue.record("not committed: \(outcome.git)"); return }
        let committed = try git("show", "--name-only", "--format=", "HEAD").split(separator: "\n").map(String.init)
        #expect(Set(committed) == Set(outcome.created))
        #expect(try git("status", "--porcelain").contains("?? notizen.txt"))
        #expect(ProjectDiscovery.containsTickets(outcome.backlogURL))

        // Second run: everything is there, nothing changed.
        #expect(throws: BacklogInstaller.InstallError.nothingToDo) { try BacklogInstaller.install(setup, in: repo.url) }
    }

    @Test func installWorksInFreshRepoAndWithoutGit() throws {
        let fresh = try TemporaryBacklog()
        _ = try GitClient.run(["init", "-q", "-b", "main"], in: fresh.url)
        _ = try GitClient.run(["config", "user.name", "Bosun Test"], in: fresh.url)
        _ = try GitClient.run(["config", "user.email", "bosun-test@example.invalid"], in: fresh.url)
        _ = try GitClient.run(["config", "commit.gpgsign", "false"], in: fresh.url)
        let first = try BacklogInstaller.install(setup, in: fresh.url)
        guard case .committed = first.git else { Issue.record("first commit missing: \(first.git)"); return }

        let plain = try TemporaryBacklog()
        let outcome = try BacklogInstaller.install(setup, in: plain.url)
        #expect(outcome.git == .notCommitted(.noRepository))
        #expect(outcome.created.count == BacklogSetup.files.count)
        #expect(!FileManager.default.fileExists(atPath: plain.url.appending(path: "backlog/done").path(percentEncoded: false)))
        // No temporary files are left behind.
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: plain.url.appending(path: "backlog").path(percentEncoded: false))
        #expect(leftovers.allSatisfy { !$0.contains(".bosun-") })
    }

    @Test func discoveryFindsEmptyBacklogWithBoardFile() throws {
        let root = try TemporaryBacklog()
        try root.write("neu/backlog/board.yml", "transitions: any\n")
        let found = ProjectDiscovery.find(in: [Project.normalize(root.url.path(percentEncoded: false))])
        #expect(found.count == 1)
    }
}
