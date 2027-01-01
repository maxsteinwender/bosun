import Foundation
import Testing
@testable import Bosun

struct StatusHistoryTests {
    private let schema = BoardSchema.standard
    private let m = StatusHistory.commitMarker

    /// Recreated output of `git log --reverse -p --unified=0`, oldest commit first.
    private var sample: String {
        """
        \(m)aaa\t2026-10-10T10:00:00+02:00\tANS-1 anlegen\t
        diff --git a/backlog/APP-1-a.md b/backlog/APP-1-a.md
        new file mode 100644
        index 0000000..1111111
        --- /dev/null
        +++ b/backlog/APP-1-a.md
        @@ -0,0 +1,6 @@
        +---
        +id: APP-1
        +title: "Kasse: FAQ"
        +status: open
        +---
        +Body mit status: egal
        diff --git a/backlog/README.md b/backlog/README.md
        --- a/backlog/README.md
        +++ b/backlog/README.md
        @@ -1 +1 @@
        -status: open
        +status: review
        \(m)bbb\t2026-10-11T10:00:00+02:00\tClaim APP-1\tClaude Opus 5.5 <noreply@anthropic.com>
        diff --git a/backlog/APP-1-a.md b/backlog/APP-1-a.md
        --- a/backlog/APP-1-a.md
        +++ b/backlog/APP-1-a.md
        @@ -4 +4 @@ title: x
        -status: open
        +status: in-progress
        \(m)ccc\t2026-10-12T10:00:00+02:00\tNur Text geändert\tClaude Opus 5.5 <noreply@anthropic.com>
        diff --git a/backlog/APP-1-a.md b/backlog/APP-1-a.md
        --- a/backlog/APP-1-a.md
        +++ b/backlog/APP-1-a.md
        @@ -6 +6 @@
        -Body mit status: egal
        +Neuer Body
        \(m)ddd\t2026-10-13T10:00:00+02:00\tANS-1: status in-progress → done (Bosun)\t
        diff --git a/backlog/APP-1-a.md b/backlog/done/APP-1-a.md
        similarity index 90%
        rename from backlog/APP-1-a.md
        rename to backlog/done/APP-1-a.md
        --- a/backlog/APP-1-a.md
        +++ b/backlog/done/APP-1-a.md
        @@ -4 +4 @@
        -status: in-progress
        +status: done
        \(m)eee\t2026-10-14T10:00:00+02:00\tAufräumen\t
        diff --git a/backlog/done/APP-1-a.md b/backlog/trash/APP-1-a.md
        similarity index 100%
        rename from backlog/done/APP-1-a.md
        rename to backlog/trash/APP-1-a.md
        """
    }

    @Test func readsStatusChangesNewestFirst() {
        let changes = StatusHistory.parse(sample, backlogPrefix: "backlog/", schema: schema)
        #expect(changes.map(\.summary) == [
            "APP-1: Done → Trash",
            "APP-1: In Progress → Done",
            "APP-1: Open → In Progress",
            "APP-1: new in Open",
        ])
        #expect(changes.map(\.author) == [.hand, .bosun, .claude, .hand])
        #expect(changes.map(\.commit) == ["eee", "ddd", "bbb", "aaa"])
        #expect(changes.allSatisfy { $0.title == "Kasse: FAQ" && $0.fileName == "APP-1-a.md" })
        #expect(changes.last?.date == (try? Date("2026-10-10T10:00:00+02:00", strategy: .iso8601)))
    }

    @Test func authorComesFromSubjectAndTrailer() {
        #expect(StatusHistory.author(subject: "X-1: status a → b (Bosun)", trailers: "") == .bosun)
        #expect(StatusHistory.author(subject: "X-1: status b → a (Bosun, rückgängig)", trailers: "") == .bosun)
        #expect(StatusHistory.author(subject: "X-1: status b → a (Bosun, undo)", trailers: "") == .bosun)
        #expect(StatusHistory.author(subject: "X-1 review", trailers: "Claude Opus 5.5 <noreply@anthropic.com>") == .claude)
        #expect(StatusHistory.author(subject: "WIP", trailers: "") == .hand)
    }

    @Test func readsRealRepoAndSkipsWhenHeadIsUnchanged() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let ticket = try repo.ticket("X-1-a.md")
        _ = try await TicketChange.apply(field: "status", value: "done", to: ticket,
                                         moveTo: BoardSchema.standard.destinationFolder(forStatus: "done", ticket: ticket, backlogURL: repo.backlog),
                                         commitMessage: "X-1: status review → done (Bosun)")

        let result = try #require(StatusHistory.load(backlogURL: repo.backlog, schema: schema, knownHead: nil))
        #expect(result.changes.first?.summary == "X-1: Review → Done")
        #expect(result.changes.first?.author == .bosun)
        #expect(result.changes.count == 3)   // two new tickets + the change
        #expect(StatusHistory.load(backlogURL: repo.backlog, schema: schema, knownHead: result.head) == nil)
    }

    @Test func folderWithoutGitHasEmptyHistory() throws {
        let folder = try TemporaryBacklog()
        let result = try #require(StatusHistory.load(backlogURL: folder.url, schema: schema, knownHead: nil))
        #expect(result.changes.isEmpty)
        #expect(StatusHistory.load(backlogURL: folder.url, schema: schema, knownHead: result.head) == nil)
    }

    @Test func activityRangeFilters() {
        let now = Date.now
        #expect(ActivityRange.today.includes(now.addingTimeInterval(-60), now: now))
        #expect(!ActivityRange.week.includes(now.addingTimeInterval(-8 * 24 * 3600), now: now))
        #expect(ActivityRange.all.includes(.distantPast, now: now))
    }
}

@MainActor
struct StoreHistoryTests {
    @Test func storeAndProjectListShowHistory() async throws {
        let repo = try GitClientTests.TemporaryRepo(withRemote: false)
        let store = BoardStore()
        await store.open(repo.backlog)
        let ticket = try #require(store.tickets(withStatus: "blocked").first)
        await store.move(ticket, to: "open")
        await store.refreshHistory()
        #expect(store.history.first?.summary == "X-2: Blocked → Open")

        let path = repo.backlog.path(percentEncoded: false)
        let list = ProjectList(projects: [Project(path: path, lastOpened: .now)], stores: [path: store], selectedPath: path)
        #expect(list.activity().first?.projectPath == path)
        list.showActivity()
        #expect(list.showsActivity)
        #expect(list.selected == nil)
    }
}

/// Opt-in: measures reading the history of a real repo, read-only.
/// `TEST_RUNNER_BOSUN_HISTORY_REPO=<path to backlog> xcodebuild … test -only-testing:BosunTests/HistoryTimingTests`
@Suite(.enabled(if: ProcessInfo.processInfo.environment["BOSUN_HISTORY_REPO"] != nil))
struct HistoryTimingTests {
    @Test func realRepoLoadsInUnderOneSecond() throws {
        let path = try #require(ProcessInfo.processInfo.environment["BOSUN_HISTORY_REPO"])
        let url = URL(filePath: path, directoryHint: .isDirectory)
        let clock = ContinuousClock()
        var result: StatusHistory.Result?
        let duration = clock.measure {
            result = StatusHistory.load(backlogURL: url, schema: .standard, knownHead: nil)
        }
        let changes = try #require(result).changes
        print("Historie: \(changes.count) Wechsel in \(duration)")
        print(changes.prefix(5).map { "\($0.date) \($0.summary) [\($0.author.map(\.rawValue) ?? "-")]" }.joined(separator: "\n"))
        #expect(duration < .seconds(1))
        #expect(changes.count > 100)
    }
}
