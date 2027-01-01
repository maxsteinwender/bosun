import CoreGraphics
import Testing
@testable import Bosun

/// Clicking "Copy ID" does not open the detail view.
struct CardTapTests {
    private let button = CGRect(x: 60, y: 10, width: 16, height: 14)

    @Test func tapOnCopyButtonDoesNotOpenDetail() {
        #expect(!TicketCardView.opensDetail(tapAt: CGPoint(x: 68, y: 17), copyButtonFrame: button))
        // A near miss still counts as the button.
        #expect(!TicketCardView.opensDetail(tapAt: CGPoint(x: 78, y: 17), copyButtonFrame: button))
    }

    @Test func tapElsewhereOrWithoutButtonOpensDetail() {
        #expect(TicketCardView.opensDetail(tapAt: CGPoint(x: 150, y: 60), copyButtonFrame: button))
        #expect(TicketCardView.opensDetail(tapAt: CGPoint(x: 68, y: 17), copyButtonFrame: .zero))
    }
}
