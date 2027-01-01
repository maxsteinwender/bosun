import Foundation
import Testing
@testable import Bosun

/// What Bosun does with the state of the remote, every case without Git.
@MainActor
struct SyncPolicyTests {
    /// Two new tickets on the remote, nothing locally.
    private func status(
        incoming: [String] = ["backlog/X-3-c.md", "backlog/X-4-d.md"], ahead: Int = 0,
        localSubjects: [String] = [], localPaths: [String] = [], uncommitted: [String] = [], tracked: Bool = false
    ) -> RemoteStatus {
        var status = RemoteStatus()
        status.backlogPrefix = "backlog/"
        status.behind = 2
        status.ahead = ahead
        status.incomingPaths = incoming
        status.localSubjects = localSubjects
        status.localPaths = localPaths
        status.uncommittedPaths = uncommitted
        status.hasUncommittedTrackedChanges = tracked
        return status
    }

    @Test func nothingIncomingIsUpToDate() {
        var upToDate = status()
        upToDate.behind = 0
        #expect(SyncPolicy.decide(upToDate, autoPull: true, manual: false) == .upToDate)
    }

    @Test func onlyTicketsArePulledAutomatically() {
        #expect(SyncPolicy.decide(status(), autoPull: true, manual: false) == .fastForward)
        #expect(SyncPolicy.decide(status(), autoPull: false, manual: false) == .offerUpdate)
    }

    @Test func codeWaitsForTheButton() {
        let withCode = status(incoming: ["backlog/X-3-c.md", "src/app.swift"])
        #expect(SyncPolicy.decide(withCode, autoPull: true, manual: false) == .offerUpdate)
        #expect(SyncPolicy.decide(withCode, autoPull: true, manual: true) == .fastForward)
    }

    @Test func uncommittedFileInTheWayBlocks() {
        let inTheWay = status(incoming: ["backlog/X-1-a.md"], uncommitted: ["backlog/X-1-a.md", "notes.txt"], tracked: true)
        #expect(SyncPolicy.decide(inTheWay, autoPull: true, manual: true) == .blocked(paths: ["backlog/X-1-a.md"]))
        // Other local changes do not get in the way of a fast-forward.
        let elsewhere = status(uncommitted: ["src/app.swift"], tracked: true)
        #expect(SyncPolicy.decide(elsewhere, autoPull: true, manual: false) == .fastForward)
    }

    @Test func ownBosunCommitsAreRebased() {
        let own = status(ahead: 1, localSubjects: ["X-2: status blocked → open (Bosun)"], localPaths: ["backlog/X-2-b.md"])
        #expect(SyncPolicy.decide(own, autoPull: true, manual: false) == .rebaseOwnCommits)
        let undo = status(ahead: 1, localSubjects: ["X-2: Verschieben rückgängig (Bosun, rückgängig)"], localPaths: ["backlog/done/X-2-b.md"])
        #expect(SyncPolicy.decide(undo, autoPull: true, manual: false) == .rebaseOwnCommits)
    }

    @Test func ownCommitsWithCodeIncomingWaitForTheButton() {
        let own = status(incoming: ["src/app.swift"], ahead: 1, localSubjects: ["X-2: status blocked → open (Bosun)"], localPaths: ["backlog/X-2-b.md"])
        #expect(SyncPolicy.decide(own, autoPull: true, manual: false) == .offerUpdate)
        #expect(SyncPolicy.decide(own, autoPull: true, manual: true) == .rebaseOwnCommits)
    }

    @Test func foreignLocalCommitsNeedManualMerge() {
        let foreign = status(ahead: 1, localSubjects: ["Neue Startseite"], localPaths: ["src/index.astro"])
        #expect(SyncPolicy.decide(foreign, autoPull: true, manual: true) == .needsManualMerge(.foreignLocalCommits))
        // Bosun message, but outside the backlog: do not merge on its own either.
        let outside = status(ahead: 1, localSubjects: ["Backlog eingerichtet (Bosun, Präfix X)"], localPaths: ["CLAUDE.md"])
        #expect(SyncPolicy.decide(outside, autoPull: true, manual: true) == .needsManualMerge(.foreignLocalCommits))
    }

    @Test func ownCommitsWithUncommittedChangesWait() {
        let own = status(
            ahead: 1, localSubjects: ["X-2: status blocked → open (Bosun)"], localPaths: ["backlog/X-2-b.md"],
            uncommitted: ["src/app.swift"], tracked: true
        )
        #expect(SyncPolicy.decide(own, autoPull: true, manual: false) == .needsManualMerge(.uncommittedChanges))
        // Only new, unknown files: a rebase still works.
        let untracked = status(
            ahead: 1, localSubjects: ["X-2: status blocked → open (Bosun)"], localPaths: ["backlog/X-2-b.md"],
            uncommitted: ["scratch.txt"], tracked: false
        )
        #expect(SyncPolicy.decide(untracked, autoPull: true, manual: false) == .rebaseOwnCommits)
    }

    @Test func backlogAtRepoRootCountsEverythingAsBacklog() {
        var root = status(incoming: ["X-3-c.md", "board.yml"])
        root.backlogPrefix = ""
        #expect(root.incomingOnlyBacklog)
        #expect(SyncPolicy.decide(root, autoPull: true, manual: false) == .fastForward)
    }

    @Test func summaryNamesTicketsOrCommits() {
        var status = RemoteStatus()
        status.behind = 2
        #expect(status.summary == "2 new commits")
        #expect(status.badgeCount == 2)
        status.incomingTickets = [
            .init(fileName: "X-3.md", ticketID: "X-3", title: "A", change: .added),
            .init(fileName: "X-4.md", ticketID: "X-4", title: "B", change: .added),
            .init(fileName: "X-1.md", ticketID: "X-1", title: "C", change: .modified),
        ]
        #expect(status.summary == "2 new, 1 changed tickets")
        #expect(status.badgeCount == 3)
        status.incomingTickets.removeLast()
        #expect(status.summary == "2 new tickets")
        status.incomingTickets.removeLast()
        #expect(status.summary == "1 new ticket")
    }

    @Test func pulledTextListsIDs() {
        var status = RemoteStatus()
        status.behind = 1
        status.incomingTickets = (12...16).map { .init(fileName: "MKT-\($0).md", ticketID: "MKT-\($0)", title: "", change: .added) }
        #expect(BoardStore.pulledText(status, place: "GitHub") == "5 tickets pulled from GitHub: MKT-12, MKT-13, MKT-14 and 2 more")
        status.incomingTickets = []
        #expect(BoardStore.pulledText(status, place: "the remote") == "Latest changes pulled from the remote")
    }

    @Test func fetchErrorsAreClassified() {
        #expect(RemoteState.needsSignIn("git@github.com: Permission denied (publickey).\nfatal: Could not read from remote repository."))
        #expect(RemoteState.needsSignIn("fatal: could not read Username for 'https://github.com': terminal prompts disabled"))
        #expect(!RemoteState.needsSignIn("ssh: Could not resolve hostname github.com: nodename nor servname provided"))
        #expect(RemoteState.reason(from: "fatal: unable to access 'https://github.com/x/y.git/': Could not resolve host: github.com\n") == "unable to access 'https://github.com/x/y.git/': Could not resolve host: github.com")
        #expect(RemoteState.reason(from: "") == "no response")
    }

    @Test func bannerTextsForEveryState() throws {
        let incoming = try #require(RemoteBanner.Content(state: .incoming(status(incoming: ["backlog/X-3-c.md", "src/a.swift"])), place: "GitHub", autoPull: true))
        #expect(incoming.button == "Update")
        #expect(incoming.detail == "Code is coming along too, so Bosun does not pull on its own.")
        let blocked = try #require(RemoteBanner.Content(state: .blocked(paths: ["backlog/X-1-a.md"], status: status()), place: "GitHub", autoPull: true))
        #expect(blocked.detail?.hasPrefix("X-1-a.md is changed here") == true)
        #expect(RemoteBanner.Content(state: .unreachable(reason: "offline", needsSignIn: false), place: "GitHub", autoPull: true) == nil)
        #expect(RemoteBanner.Content(state: .unreachable(reason: "x", needsSignIn: true), place: "GitHub", autoPull: true)?.title == "Sync with GitHub failed: not signed in")
        #expect(RemoteBanner.Content(state: .upToDate, place: "GitHub", autoPull: true) == nil)
    }
}
