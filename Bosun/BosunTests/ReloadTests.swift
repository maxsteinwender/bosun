import Foundation
import Testing
@testable import Bosun

/// No reload gets lost.
@MainActor
struct ReloadTests {
    @Test(.timeLimit(.minutes(1)))
    func everyReloadSeesTheLatestFile() async throws {
        let backlog = try TemporaryBacklog()
        try backlog.write("backlog/X-1-a.md", "---\nid: X-1\nstatus: open\n---\n")
        let store = BoardStore(schema: .standard)
        await store.open(backlog.url.appending(path: "backlog"))

        for round in 0..<30 {
            let status = round.isMultiple(of: 2) ? "review" : "open"
            try backlog.write("backlog/X-1-a.md", "---\nid: X-1\nstatus: \(status)\n---\n")
            // Several requests at once, plus the folder watcher fires: each one has to see the new state.
            async let first: Void = store.reload()
            async let second: Void = store.reload()
            await store.reload()
            _ = await (first, second)
            #expect(store.tickets(withStatus: status).map(\.ticketID) == ["X-1"], "Round \(round): \(status) missing")
        }
    }
}
