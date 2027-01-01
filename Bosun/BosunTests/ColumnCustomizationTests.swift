import Foundation
import Testing
@testable import Bosun

/// Rename and hide columns, only within Bosun.
@MainActor
struct ColumnCustomizationTests {
    @Test func renameKeepsStatusAndCanBeUndone() {
        var custom = ColumnCustomization()
        custom.rename("review", to: "Zu prüfen", original: "Review")
        let schema = BoardSchema.standard.renamingColumns(custom.titles)
        #expect(schema.column(forStatus: "review").title == "Zu prüfen")
        #expect(schema.column(forStatus: "review").id == "review")
        #expect(schema.column(forStatus: "open").title == "Open")

        // Empty or the original name again: the rename is gone.
        custom.rename("review", to: "  ", original: "Review")
        #expect(custom.titles.isEmpty)
        custom.rename("review", to: "Review", original: "Review")
        #expect(custom.titles.isEmpty)
    }

    @Test func typingTrailingSpaceIsKeptButNotShown() {
        var custom = ColumnCustomization()
        custom.rename("review", to: "Zu ", original: "Review")
        #expect(custom.titles["review"] == "Zu ")
        #expect(BoardSchema.standard.renamingColumns(custom.titles).column(forStatus: "review").title == "Zu")
    }

    @Test func hideShowAndUnknownStatusIgnored() {
        var custom = ColumnCustomization(titles: ["gibt-es-nicht": "X"])
        custom.setHidden("parked", true)
        custom.setHidden("review", true)
        custom.setHidden("review", false)
        #expect(custom.visible(BoardSchema.standard.columns).map(\.id) == ["blocked", "open", "planned", "in-progress", "review", "done"])
        #expect(BoardSchema.standard.renamingColumns(custom.titles).columns.map(\.title) == BoardSchema.standard.columns.map(\.title))
    }

    @Test func encodeDropsEmptyEntriesAndRoundTrips() {
        let all = [
            "/a/backlog": ColumnCustomization(titles: ["review": "Zu prüfen"], hidden: ["parked"]),
            "/b/backlog": ColumnCustomization(),
        ]
        let decoded = ColumnCustomization.decode(ColumnCustomization.encode(all))
        #expect(decoded.keys.sorted() == ["/a/backlog"])
        #expect(decoded["/a/backlog"] == all["/a/backlog"])
        #expect(ColumnCustomization.decode("kaputt").isEmpty)
    }

    @Test func storeShowsRenamedColumnsEverywhere() {
        // Without a backlog path the store saves nothing, the test host's settings stay untouched.
        let store = BoardStore(schema: .standard)
        store.columnCustomization.rename("review", to: "Zu prüfen", original: "Review")
        #expect(store.schema.column(forStatus: "review").title == "Zu prüfen")
        #expect(store.baseSchema.column(forStatus: "review").title == "Review")
    }

    @Test func saveAndLoadPerProject() throws {
        let defaults = try #require(UserDefaults(suiteName: "bosun-tests-\(UUID().uuidString)"))
        let custom = ColumnCustomization(titles: ["open": "New"], hidden: ["parked"])
        ColumnCustomization.save(custom, for: "/x/backlog", defaults: defaults)
        #expect(ColumnCustomization.load(for: "/x/backlog", defaults: defaults) == custom)
        #expect(ColumnCustomization.load(for: "/y/backlog", defaults: defaults).isEmpty)
    }
}
