import Testing
@testable import Bosun

struct ColumnOrderTests {
    private let columns = BoardSchema.standard.columns
    private var ids: [String] { columns.map(\.id) }

    @Test func emptyOrderKeepsSchema() {
        #expect(ColumnOrder.apply([], to: columns).map(\.id) == ids)
    }

    @Test func savedOrderWinsAndNewColumnsStayNearTheirNeighbour() {
        // "planned" is missing from the saved order, e.g. because it was newly added to the schema.
        let saved = ["review", "open", "blocked", "in-progress", "done", "parked"]
        let result = ColumnOrder.apply(saved, to: columns).map(\.id)
        #expect(result.first == "review")
        #expect(Set(result) == Set(ids))
        // planned came after open in the schema, so it now also goes right after open.
        #expect(result.firstIndex(of: "planned") == result.firstIndex(of: "open")! + 1)
    }

    @Test func moveOntoTarget() {
        let order = ["a", "b", "c", "d"]
        #expect(ColumnOrder.move("d", onto: "b", in: order) == ["a", "d", "b", "c"])   // to the left: before it
        #expect(ColumnOrder.move("a", onto: "c", in: order) == ["b", "c", "a", "d"])   // to the right: after it
        #expect(ColumnOrder.move("a", onto: "d", in: order) == ["b", "c", "d", "a"])   // all the way to the end
        #expect(ColumnOrder.move("b", onto: "b", in: order) == order)
        #expect(ColumnOrder.move("x", onto: "b", in: order) == order)
    }

    @Test func storageRoundTrip() {
        let orders = ["/p/a/backlog": ["review", "open"]]
        #expect(ColumnOrder.decode(ColumnOrder.encode(orders)) == orders)
        #expect(ColumnOrder.decode("kaputt").isEmpty)
    }
}
