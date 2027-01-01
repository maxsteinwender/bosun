import AppKit
import SwiftUI
import Testing
@testable import Bosun

/// Hovering does not change the height of a card.
@MainActor
struct CardHeightTests {
    private func height(_ view: some View) -> CGFloat {
        let host = NSHostingView(rootView: view.frame(width: 280))
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    @Test func hoverKeepsCardHeight() {
        for ticket in [PreviewData.normal, PreviewData.longTitle, PreviewData.blockedByOther] {
            let resting = height(TicketCardView(ticket: ticket))
            let hovered = height(TicketCardView(ticket: ticket, previewHover: true))
            #expect(resting == hovered, "\(ticket.ticketID): \(resting) resting, \(hovered) hovered")
        }
    }

    @Test func claudeWorkingKeepsCardHeight() {
        let ticket = PreviewData.normal
        #expect(height(TicketCardView(ticket: ticket)) == height(TicketCardView(ticket: ticket, isClaudeWorking: true)))
    }
}
