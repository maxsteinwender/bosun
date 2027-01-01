import Foundation
import Testing
@testable import Bosun

@MainActor
struct AppUpdaterTests {
    @Test(arguments: [(nil, false), ("", false), ("not a key", false), ("c2hvcnQ=", false), (Data(count: 32).base64EncodedString(), true)])
    func recognizesAPublicKey(text: String?, expected: Bool) {
        #expect(AppUpdater.isPublicKey(text) == expected)
    }

    /// Without these entries Sparkle would accept an update that nobody signed.
    @Test func feedIsSignedAndFromOurRepo() throws {
        let feed = try #require(Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String)
        #expect(feed.hasPrefix(AppInfo.repositoryURL.absoluteString + "/releases/"))
        #expect(AppUpdater.hasPublicKey())
        #expect(Bundle.main.object(forInfoDictionaryKey: "SURequireSignedFeed") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "SUVerifyUpdateBeforeExtraction") as? Bool == true)
    }

    @Test func testsNeverLookForUpdates() {
        #expect(!AppUpdater.shared.isAvailable)
        #expect(!AppUpdater.shared.canCheck)
    }

    @Test func licenseOfSparkleIsInTheApp() throws {
        let sparkle = try #require(AppInfo.acknowledgements.first { $0.name == "Sparkle" })
        #expect(sparkle.license.contains("Andy Matuschak"))
        #expect(sparkle.license.contains("bsdiff"))
    }
}

struct SampleBacklogTests {
    @Test func createsACompleteBacklogWithoutWarnings() throws {
        let root = try TemporaryBacklog()
        let backlog = try SampleBacklog.create(in: root.url.appending(path: "Sample", directoryHint: .isDirectory))
        let result = try BacklogScanner.load(backlogURL: backlog, schema: .standard)
        #expect(result.issues.isEmpty)
        #expect(result.tickets.count == SampleBacklog.tickets.count)
        #expect(result.tickets.allSatisfy { $0.parseWarning == nil && $0.severity != nil })
        #expect(!result.needsSetup)
        #expect(Set(result.tickets.map(\.status)) == Set(result.schema.columns.map(\.id)))
        #expect(try GitClient.run(["status", "--porcelain"], in: backlog).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.url.path(percentEncoded: false)) == ["Sample"])
    }

    @Test func existingSampleIsLeftAlone() throws {
        let root = try TemporaryBacklog()
        try root.write("Sample/backlog/DEMO-01-drag-me.md", "changed")
        let backlog = try SampleBacklog.create(in: root.url.appending(path: "Sample", directoryHint: .isDirectory))
        #expect(try String(contentsOf: backlog.appending(path: "DEMO-01-drag-me.md"), encoding: .utf8) == "changed")
        #expect(try FileManager.default.contentsOfDirectory(atPath: backlog.path(percentEncoded: false)).count == 1)
    }
}

struct FeedbackLinkTests {
    private static let templates = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: ".github/ISSUE_TEMPLATE")

    private func query(_ url: URL) throws -> [String: String] {
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    @Test func problemOpensTheFormWithTheVersions() throws {
        let values = try query(AppInfo.reportProblemURL)
        let form = try String(contentsOf: Self.templates.appending(path: try #require(values["template"])), encoding: .utf8)
        // GitHub fills in a field only if the name in the link is its id in the form.
        #expect(form.contains("id: version"))
        let version = try #require(values["version"])
        #expect(version.hasPrefix("Bosun ") && version.contains("macOS ") && !version.contains("?"))
    }

    @Test func ideaOpensAnExistingForm() throws {
        let template = try #require(try query(AppInfo.suggestIdeaURL)["template"])
        #expect(FileManager.default.fileExists(atPath: Self.templates.appending(path: template).path))
    }
}
