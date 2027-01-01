import Foundation
import Testing
@testable import Bosun

@MainActor
struct ReviewNotifierTests {
    private func change(_ id: String, to: String, project: String = "/p/acme/backlog") -> StatusChange {
        StatusChange(
            projectPath: project, ticketID: id, title: "Titel \(id)", fileName: "\(id)-x.md",
            from: "in-progress", fromTitle: "In Progress", to: to, toTitle: to, date: .now
        )
    }

    private let name: (String) -> String = { $0.contains("bosun") ? "bosun" : "acme" }

    @Test func singleReviewGetsItsOwnMessage() throws {
        let message = try #require(ReviewNotifier.message(for: [change("APP-44", to: "review")], projectName: name))
        #expect(message.title == "APP-44 is ready for review")
        #expect(message.subtitle == "acme")
        #expect(message.body == "Titel APP-44")
        #expect(message.fileName == "APP-44-x.md")
        #expect(message.projectPath == "/p/acme/backlog")
    }

    @Test func otherStatusesAreIgnored() {
        let changes = [change("APP-44", to: "done"), change("APP-45", to: "open")]
        #expect(ReviewNotifier.message(for: changes, projectName: name) == nil)
    }

    @Test func severalReviewsAreBundled() throws {
        let changes = [
            change("APP-44", to: "review"),
            change("APP-45", to: "done"),
            change("BOS-02", to: "review", project: "/p/bosun/backlog"),
        ]
        let message = try #require(ReviewNotifier.message(for: changes, projectName: name))
        #expect(message.title == "2 tickets are ready for review")
        #expect(message.subtitle == "acme, bosun")
        #expect(message.body == "APP-44, BOS-02")
        #expect(message.fileName == "APP-44-x.md")
    }
}
