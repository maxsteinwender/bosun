import CoreGraphics
import Foundation
import Testing
@testable import Bosun

@MainActor
struct BoardDragTests {
    private let frames: [String: CGRect] = [
        "blocked": CGRect(x: 16, y: 16, width: 280, height: 600),
        "open": CGRect(x: 308, y: 16, width: 280, height: 600),
    ]

    @Test func findsColumnByHorizontalPositionOnly() {
        #expect(BoardDrag.column(at: 20, in: frames) == "blocked")
        #expect(BoardDrag.column(at: 400, in: frames) == "open")
        #expect(BoardDrag.column(at: 300, in: frames) == nil)   // gap between the columns
        #expect(BoardDrag.column(at: 2000, in: frames) == nil)
    }

    @Test(arguments: [(10.0, -1), (59.0, -1), (500.0, 0), (941.0, 1), (990.0, 1)])
    func autoscrollNearEdges(x: Double, expected: Int) {
        let viewport = CGRect(x: 0, y: 0, width: 1000, height: 600)
        #expect(BoardDrag.autoscrollDirection(at: x, viewport: viewport) == expected)
    }

    @Test func noAutoscrollInTinyViewport() {
        #expect(BoardDrag.autoscrollDirection(at: 5, viewport: CGRect(x: 0, y: 0, width: 100, height: 100)) == 0)
    }

    @Test func cardFollowsTheGrabPoint() {
        var drag = PreviewData.drag(phase: .dragging)
        drag.location = CGPoint(x: 500, y: 300)
        #expect(drag.cardOrigin == CGPoint(x: 460, y: 280))
        let gap = CGRect(x: 900, y: 120, width: 264, height: 92)
        #expect(drag.location(placingCardAt: gap) == CGPoint(x: 940, y: 140))
    }

    @Test func gapGoesWhereTheTicketWouldBeSorted() {
        let store = BoardStore(backlogURL: nil, tickets: [
            PreviewData.ticket("A-1", "blocker", status: "open", severity: .blocker),
            PreviewData.ticket("A-2", "niedrig", status: "open", severity: .low),
        ])
        let open = BoardSchema.standard.column(forStatus: "open")
        let visible = store.tickets(in: open)
        let mittel = PreviewData.ticket("B-1", "mittel", status: "blocked", severity: .medium)
        let idee = PreviewData.ticket("B-2", "idee", status: "blocked", severity: .idea)

        #expect(store.insertionIndex(for: mittel, into: open, among: visible) == 1)
        #expect(store.insertionIndex(for: idee, into: open, among: visible) == 2)
    }

    @Test func gapInDoneIsAtTheTop() {
        let store = BoardStore(backlogURL: nil, tickets: [
            PreviewData.ticket("A-1", "gestern", status: "done", doneDaysAgo: 1),
        ])
        let done = BoardSchema.standard.column(forStatus: "done")
        let review = PreviewData.ticket("B-1", "review", status: "review")
        #expect(store.insertionIndex(for: review, into: done, among: store.tickets(in: done)) == 0)
    }
}
