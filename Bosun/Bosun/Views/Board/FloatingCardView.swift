import SwiftUI

/// The card floating above the board while dragging: lifted, slightly tilted, with a shadow.
struct FloatingCardView: View {
    let drag: BoardDrag
    /// For previews only: shows the lifted state right away, without animation.
    var previewLifted = false

    @State private var isLifted = false

    private var lifted: Bool { (isLifted || previewLifted) && drag.phase == .dragging }

    var body: some View {
        TicketCardView(ticket: drag.ticket, isPending: drag.phase == .committing)
            .frame(width: drag.cardSize.width, height: drag.cardSize.height)
            .scaleEffect(lifted ? 1.04 : 1)
            .rotationEffect(.degrees(lifted ? 2 : 0))
            .shadow(color: .black.opacity(lifted ? 0.25 : 0.1), radius: lifted ? 16 : 4, y: lifted ? 10 : 2)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: lifted)
            .onAppear { isLifted = true }
            .allowsHitTesting(false)
    }
}

#Preview("Lifted") {
    FloatingCardView(drag: PreviewData.drag(phase: .dragging), previewLifted: true)
        .padding(40)
        .frame(width: 400, height: 220)
}

#Preview("Sitting in the gap") {
    FloatingCardView(drag: PreviewData.drag(phase: .committing))
        .padding(40)
        .frame(width: 400, height: 220)
}
