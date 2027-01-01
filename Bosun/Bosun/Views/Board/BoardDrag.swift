import CoreGraphics
import Foundation

/// State of a dragged card. All positions are in the board's coordinate space (`BoardView.coordinateSpace`).
struct BoardDrag: Equatable {
    enum Phase: Equatable {
        /// The card follows the mouse.
        case dragging
        /// Released over an allowed column: the card sits in the gap while Bosun writes.
        case committing
        /// Cancelled, the card springs back to its place.
        case returning
    }

    let ticket: Ticket
    let cardSize: CGSize
    /// Where the mouse grabbed the card, measured from its top left corner.
    let grabOffset: CGSize
    /// Where the card was at the start. Updated if the board scrolls.
    var originFrame: CGRect
    /// Mouse position.
    var location: CGPoint
    /// Column under the mouse (status value), `nil` outside all columns.
    var targetColumnID: String?
    var phase: Phase = .dragging

    /// Top left corner of the floating card.
    var cardOrigin: CGPoint {
        CGPoint(x: location.x - grabOffset.width, y: location.y - grabOffset.height)
    }

    /// Mouse position at which the card sits exactly on `frame`.
    func location(placingCardAt frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + grabOffset.width, y: frame.minY + grabOffset.height)
    }

    /// The column under `x`. Only the width counts, so you can also drop below a short column.
    static func column(at x: CGFloat, in frames: [String: CGRect]) -> String? {
        frames.first { $0.value.minX <= x && x <= $0.value.maxX }?.key
    }

    /// −1 scroll left, +1 scroll right, 0 none, depending on how close the mouse is to the edge of the visible board.
    static func autoscrollDirection(at x: CGFloat, viewport: CGRect, edge: CGFloat = 60) -> Int {
        guard viewport.width > edge * 2 else { return 0 }
        if x < viewport.minX + edge { return -1 }
        if x > viewport.maxX - edge { return 1 }
        return 0
    }
}

/// What a card reports to the board while being dragged.
struct CardDragActions {
    /// Mouse moved: ticket, mouse position, start position, card frame (all in board space).
    var changed: (Ticket, CGPoint, CGPoint, CGRect) -> Void = { _, _, _, _ in }
    /// Mouse released.
    var ended: () -> Void = {}
    /// The gesture was cancelled (e.g. because the card disappeared).
    var cancelled: () -> Void = {}
}
